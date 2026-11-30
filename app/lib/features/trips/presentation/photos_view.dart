import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/offline_sync.dart';
import '../data/photo_models.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'documents_view.dart';
import 'map_background.dart';

/// Foto o video scelto dal telefono, con la data del file.
typedef PickedPhoto = ({String name, List<int> bytes, DateTime? modifiedAt});

/// Scelta delle foto e immagini: sostituibili nei test.
class PhotosPlatform {
  const PhotosPlatform();

  /// Su Android sceglie MainActivity (canale travel_planner/media), che chiede il permesso di leggere la posizione
  /// dello scatto: con i picker normali Android la toglie dai metadati e la foto non finisce sulla tappa.
  static const _media = MethodChannel('travel_planner/media');

  Future<List<PickedPhoto>> pick() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final files = await _media.invokeListMethod<Map<Object?, Object?>>('pick') ?? const [];
      return [
        for (final f in files)
          (
            name: f['name']! as String,
            bytes: f['bytes']! as Uint8List,
            modifiedAt: f['modifiedAt'] is int ? DateTime.fromMillisecondsSinceEpoch(f['modifiedAt']! as int) : null,
          ),
      ];
    }
    final files = await FilePicker.pickFiles(type: FileType.media);
    return [
      for (final f in files) (name: f.name, bytes: await f.readAsBytes(), modifiedAt: null),
    ];
  }

  ImageProvider image(String url) => NetworkImage(url);
}

final photosPlatformProvider = Provider<PhotosPlatform>((ref) => const PhotosPlatform());

/// Foto del viaggio in attesa di invio (scelte senza rete o con Immich che non rispondeva).
final pendingPhotosProvider = StreamProvider.autoDispose.family<List<PendingUpload>, String>((ref, tripId) => ref
    .watch(offlineStoreProvider)
    .watchUploads()
    .map((all) => [for (final u in all) if (u.tripId == tripId && u.kind == PendingUpload.photo) u]));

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

  /// Foto sulla mappa invece che in elenco.
  var _map = false;

  Trip get trip => widget.trip;

  /// Senza rete, o se il server non risponde, le foto vanno in coda e partono da sole al ritorno della rete
  /// (cartella privata dell'app, come le foto degli scontrini). Un rifiuto del server (es. formato) si mostra subito.
  Future<void> _upload(TripPhotos current) async {
    final picked = await ref.read(photosPlatformProvider).pick();
    if (picked.isEmpty || !mounted) return;
    final tooLarge = picked.where((p) => p.bytes.length > current.maxBytes).toList();
    final files = picked.where((p) => p.bytes.length <= current.maxBytes).toList();
    String? error = tooLarge.isEmpty ? null : l10n.photosTooLarge(tooLarge.length, current.maxBytes ~/ (1024 * 1024));
    setState(() => _progress = (0, files.length));
    final repository = ref.read(tripsRepositoryProvider);
    final store = ref.read(offlineStoreProvider);
    final offline = ref.read(connectivityProvider) == NetworkStatus.offline;
    var done = 0;
    var queued = 0;
    for (final f in files) {
      // Dopo il primo errore di rete anche le altre vanno in coda, senza aspettare un altro errore.
      var later = offline || queued > 0;
      if (!later) {
        try {
          await repository.uploadPhoto(trip.id, bytes: f.bytes, fileName: f.name, modifiedAt: f.modifiedAt);
          done++;
        } on ApiException catch (e) {
          if (e.statusCode != null && e.statusCode! < 500) {
            error = e.message;
            break;
          }
          later = true;
        }
      }
      if (later) {
        await store.enqueueUpload(tripId: trip.id, fileName: f.name, bytes: f.bytes, kind: PendingUpload.photo, modifiedAt: f.modifiedAt);
        queued++;
      }
      if (mounted) setState(() => _progress = (done + queued, files.length));
    }
    if (!mounted) return;
    setState(() => _progress = null);
    ref.invalidate(tripPhotosProvider(trip.id));
    showMessage(context, error ?? (queued > 0 ? l10n.photosQueued(queued) : l10n.photosUploaded(done)));
  }

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(tripPhotosProvider(trip.id));
    // Quando parte una foto dalla coda, l'album si ricarica.
    ref.listen(pendingPhotosProvider(trip.id), (previous, next) {
      if ((next.value?.length ?? 0) < (previous?.value?.length ?? 0)) ref.invalidate(tripPhotosProvider(trip.id));
    });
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

    final pending = _PendingPhotos(tripId: trip.id);
    if (value.photos.isEmpty) {
      return ListView(padding: padding, children: [
        pending,
        EmptyState(icon: Icons.photo_library_outlined, title: l10n.photosEmptyTitle, message: l10n.photosEmptyBody, action: upload),
      ]);
    }

    final located = value.photos.where((p) => p.latitude != null && p.longitude != null).toList();
    final showMap = _map && located.isNotEmpty;
    final header = [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l10n.photosCount(value.photos.length), style: textTheme.titleMedium),
          upload,
          ?openAlbum,
          if (located.isNotEmpty)
            SegmentedButton<bool>(
              key: const Key('photos-mode'),
              showSelectedIcon: false,
              // Sul telefono solo le icone, così sta nella riga di "Apri in Immich".
              segments: [
                ButtonSegment(value: false, icon: const Icon(Icons.grid_view, size: 18), tooltip: compact ? l10n.photosGrid : null,
                    label: compact ? null : Text(l10n.photosGrid)),
                ButtonSegment(value: true, icon: const Icon(Icons.map_outlined, size: 18), tooltip: compact ? l10n.photosMap : null,
                    label: compact ? null : Text(l10n.photosMap)),
              ],
              selected: {showMap},
              onSelectionChanged: (s) => setState(() => _map = s.single),
            ),
        ],
      ),
      pending,
    ];

    if (showMap) {
      final missing = value.photos.length - located.length;
      return Padding(
        padding: padding.copyWith(bottom: compact ? 12 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...header,
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: PhotoMap(photos: located, describe: _describe),
              ),
            ),
            if (missing > 0) ...[
              const SizedBox(height: 6),
              Text(l10n.photosWithoutPosition(missing), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
            ],
          ],
        ),
      );
    }

    final sections = _sections(value.photos);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListView(
          padding: padding,
          children: [
            ...header,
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

/// Foto in attesa di invio: miniature dal telefono e "Invia ora" (es. dopo che Immich è tornato).
class _PendingPhotos extends ConsumerWidget {
  const _PendingPhotos({required this.tripId});

  final String tripId;

  static const _images = {'.jpg', '.jpeg', '.png', '.webp', '.gif'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingPhotosProvider(tripId)).value ?? const [];
    if (pending.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    final store = ref.watch(offlineStoreProvider);
    return Container(
      key: const Key('pending-photos'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.contour),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.cloud_upload_outlined, size: 20, color: AppColors.water),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.photosPending(pending.length), style: textTheme.titleSmall)),
            TextButton(
              key: const Key('send-pending-photos'),
              onPressed: () => ref.read(offlineSyncProvider.notifier).flush(),
              child: Text(l10n.photosSendNow),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final u in pending.take(12))
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox.square(
                    dimension: 56,
                    child: _images.any((e) => u.fileName.toLowerCase().endsWith(e))
                        ? FutureBuilder<List<int>?>(
                            future: store.uploadBytes(u.id),
                            builder: (_, snapshot) => switch (snapshot.data) {
                              final bytes? => Image.memory(Uint8List.fromList(bytes), fit: BoxFit.cover, cacheWidth: 160,
                                  errorBuilder: (_, _, _) => const _PendingTile(icon: Icons.image_outlined)),
                              _ => const _PendingTile(icon: Icons.image_outlined),
                            },
                          )
                        : const _PendingTile(icon: Icons.videocam_outlined),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => ColoredBox(color: AppColors.contour, child: Icon(icon, color: AppColors.muted));
}

/// Foto con la posizione dello scatto sulla mappa: miniature che aprono la foto a tutto schermo.
class PhotoMap extends ConsumerWidget {
  const PhotoMap({super.key, required this.photos, required this.describe});

  final List<TripPhoto> photos;
  final String Function(TripPhoto) describe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final platform = ref.watch(photosPlatformProvider);
    final background = ref.watch(mapAttributionProvider);
    final points = [for (final p in photos) LatLng(p.latitude!, p.longitude!)];
    return FlutterMap(
      key: ValueKey(photos.map((p) => p.id).join(',')),
      options: MapOptions(
        backgroundColor: AppColors.paper,
        initialCameraFit: points.length == 1 ? null : CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(48), maxZoom: 17),
        initialCenter: points.first,
        initialZoom: 16,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        const MapBackground(),
        MarkerLayer(
          markers: [
            for (final (i, p) in photos.indexed)
              Marker(
                point: points[i],
                width: 52,
                height: 52,
                child: Semantics(
                  label: describe(p),
                  button: true,
                  child: GestureDetector(
                    key: Key('photo-map-${p.id}'),
                    onTap: () => showPhotoViewer(context, photos, i, describe),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.contour,
                        border: Border.all(color: Colors.white, width: 3),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 5, offset: Offset(0, 2))],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image(
                              image: platform.image(p.thumbnailUrl),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: AppColors.muted, size: 20),
                            ),
                            if (p.isVideo) const Icon(Icons.play_circle_outline, color: Colors.white, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (background != null)
          Align(
            alignment: Alignment.topLeft,
            child: Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppColors.surface.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(4)),
              child: Text(background, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ),
          ),
      ],
    );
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
