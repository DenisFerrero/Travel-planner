import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/photo_models.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'documents_view.dart';

/// Foto o video scelto dal telefono, con la data del file.
typedef PickedPhoto = ({String name, List<int> bytes, DateTime? modifiedAt});

/// Scelta delle foto e immagini: sostituibili nei test.
class PhotosPlatform {
  const PhotosPlatform();

  Future<List<PickedPhoto>> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.media);
    return [
      for (final f in files) (name: f.name, bytes: await f.readAsBytes(), modifiedAt: null),
    ];
  }

  ImageProvider image(String url) => NetworkImage(url);
}

final photosPlatformProvider = Provider<PhotosPlatform>((ref) => const PhotosPlatform());

/// Foto del viaggio dall'album Immich condiviso, raggruppate per giornata e tappa.
class PhotosView extends ConsumerStatefulWidget {
  const PhotosView({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<PhotosView> createState() => _PhotosViewState();
}

class _PhotosViewState extends ConsumerState<PhotosView> {
  /// Caricamento in corso: (caricate, totale).
  (int, int)? _progress;

  Trip get trip => widget.trip;

  Future<void> _upload(TripPhotos current) async {
    final picked = await ref.read(photosPlatformProvider).pick();
    if (picked.isEmpty || !mounted) return;
    final tooLarge = picked.where((p) => p.bytes.length > current.maxBytes).toList();
    final files = picked.where((p) => p.bytes.length <= current.maxBytes).toList();
    String? error = tooLarge.isEmpty ? null : l10n.photosTooLarge(tooLarge.length, current.maxBytes ~/ (1024 * 1024));
    setState(() => _progress = (0, files.length));
    final repository = ref.read(tripsRepositoryProvider);
    var done = 0;
    for (final f in files) {
      try {
        await repository.uploadPhoto(trip.id, bytes: f.bytes, fileName: f.name, modifiedAt: f.modifiedAt);
        done++;
      } on ApiException catch (e) {
        error = e.message;
        break;
      }
      if (mounted) setState(() => _progress = (done, files.length));
    }
    if (!mounted) return;
    setState(() => _progress = null);
    ref.invalidate(tripPhotosProvider(trip.id));
    showMessage(context, error ?? l10n.photosUploaded(done));
  }

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(tripPhotosProvider(trip.id));
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final padding = EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 12 : 24, compact ? 16 : 24, 32);
    return switch (photos) {
      AsyncData(:final value) when !value.available => ListView(padding: padding, children: [
          EmptyState(icon: Icons.photo_library_outlined, title: l10n.photosOffTitle, message: l10n.photosOffBody),
        ]),
      AsyncData(:final value) => _gallery(context, value, compact, padding),
      // Anche mentre Riverpod riprova da solo (stato "in caricamento" con l'errore precedente).
      AsyncValue(:final error?) => LoadError(
          message: error is ApiException ? error.message : l10n.photosLoadFailed,
          onRetry: () => ref.invalidate(tripPhotosProvider(trip.id)),
        ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _gallery(BuildContext context, TripPhotos value, bool compact, EdgeInsets padding) {
    final textTheme = Theme.of(context).textTheme;
    final progress = _progress;
    final upload = FilledButton.icon(
      key: const Key('upload-photos'),
      onPressed: progress == null ? () => _upload(value) : null,
      icon: const Icon(Icons.add_photo_alternate_outlined),
      label: Text(progress == null ? l10n.photosAdd : l10n.photosUploading(progress.$1, progress.$2)),
    );
    final albumUrl = value.albumUrl;
    final openAlbum = albumUrl == null
        ? null
        : OutlinedButton.icon(
            onPressed: () => ref.read(documentsPlatformProvider).open(Uri.parse(albumUrl)),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(l10n.photosOpenImmich),
          );

    if (value.photos.isEmpty) {
      return ListView(padding: padding, children: [
        EmptyState(icon: Icons.photo_library_outlined, title: l10n.photosEmptyTitle, message: l10n.photosEmptyBody, action: upload),
      ]);
    }

    final sections = _sections(value.photos);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(
          padding: padding,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l10n.photosCount(value.photos.length), style: textTheme.titleMedium),
                upload,
                ?openAlbum,
              ],
            ),
            const SizedBox(height: 6),
            Text(l10n.photosHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
            for (final s in sections) ...[
              const SizedBox(height: 20),
              Text(s.title, style: textTheme.titleSmall?.copyWith(color: AppColors.water)),
              for (final g in s.groups) ...[
                if (g.$1 != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(Icons.place_outlined, size: 16, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Flexible(child: Text(g.$1!, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted), overflow: TextOverflow.ellipsis)),
                  ]),
                ],
                const SizedBox(height: 8),
                _Grid(photos: g.$2, all: value.photos, compact: compact, describe: _describe),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// Giornate in ordine, poi le foto fuori dalle date del viaggio. In ogni giornata prima le tappe, poi il resto.
  List<({String title, List<(String?, List<TripPhoto>)> groups})> _sections(List<TripPhoto> photos) {
    final result = <({String title, List<(String?, List<TripPhoto>)> groups})>[];
    for (final (i, day) in trip.days.indexed) {
      final inDay = photos.where((p) => p.dayId == day.id).toList();
      if (inDay.isEmpty) continue;
      final groups = <(String?, List<TripPhoto>)>[
        for (final stop in day.stops)
          if (inDay.where((p) => p.stopId == stop.id).toList() case final atStop when atStop.isNotEmpty) (stop.name, atStop),
      ];
      final other = inDay.where((p) => p.stopId == null || !day.stops.any((s) => s.id == p.stopId)).toList();
      if (other.isNotEmpty) groups.add((groups.isEmpty ? null : l10n.photosElsewhere, other));
      result.add((title: l10n.dayHeading(i + 1, Fmt.longDate(day.date)), groups: groups));
    }
    final outside = photos.where((p) => p.dayId == null || !trip.days.any((d) => d.id == p.dayId)).toList();
    if (outside.isNotEmpty) result.add((title: l10n.photosOutside, groups: [(null, outside)]));
    return result;
  }

  /// "sab 10 apr, 11:20 · Colosseo"
  String _describe(TripPhoto p) {
    final taken = p.takenAt;
    final stop = trip.days.expand((d) => d.stops).where((s) => s.id == p.stopId).firstOrNull;
    return [
      if (taken != null) '${Fmt.shortDate(taken)}, ${Fmt.clock(taken.hour * 60 + taken.minute)}',
      ?stop?.name,
    ].join(', ');
  }
}

class _Grid extends ConsumerWidget {
  const _Grid({required this.photos, required this.all, required this.compact, required this.describe});

  final List<TripPhoto> photos;
  final List<TripPhoto> all;
  final bool compact;
  final String Function(TripPhoto) describe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final platform = ref.watch(photosPlatformProvider);
    final size = compact ? 104.0 : 148.0;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in photos)
          Semantics(
            label: describe(p),
            button: true,
            child: InkWell(
              key: Key('photo-${p.id}'),
              onTap: () => showPhotoViewer(context, all, all.indexOf(p), describe),
              borderRadius: BorderRadius.circular(6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image(
                        image: platform.image(p.thumbnailUrl),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.contour, child: Icon(Icons.broken_image_outlined, color: AppColors.muted)),
                      ),
                      if (p.isVideo)
                        const Align(alignment: Alignment.center, child: Icon(Icons.play_circle_outline, color: Colors.white, size: 36)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Foto a tutto schermo, si scorre tra quelle del viaggio; i video e gli originali si aprono nel browser.
Future<void> showPhotoViewer(BuildContext context, List<TripPhoto> photos, int index, String Function(TripPhoto) describe) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PhotoViewer(photos: photos, initial: index, describe: describe),
    ));

class _PhotoViewer extends ConsumerStatefulWidget {
  const _PhotoViewer({required this.photos, required this.initial, required this.describe});

  final List<TripPhoto> photos;
  final int initial;
  final String Function(TripPhoto) describe;

  @override
  ConsumerState<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<_PhotoViewer> {
  late final _pages = PageController(initialPage: widget.initial);
  late var _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final platform = ref.watch(photosPlatformProvider);
    final photo = widget.photos[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.describe(photo), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white)),
        actions: [
          IconButton(
            tooltip: photo.isVideo ? l10n.photosPlayVideo : l10n.photosOpenOriginal,
            onPressed: () => ref.read(documentsPlatformProvider).open(Uri.parse(photo.originalUrl)),
            icon: Icon(photo.isVideo ? Icons.play_arrow : Icons.download_outlined),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          child: Center(
            child: Image(
              image: platform.image(widget.photos[i].previewUrl),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
            ),
          ),
        ),
      ),
    );
  }
}
