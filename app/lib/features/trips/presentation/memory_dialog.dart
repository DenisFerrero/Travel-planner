import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/memory_models.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'documents_view.dart';

Future<void> showMemoryDialog(BuildContext context, Trip trip) =>
    showDialog<void>(context: context, builder: (_) => _MemoryDialog(trip: trip));

/// Pagina ricordo: un link in sola lettura al viaggio, generato dal server, da mandare a chi non usa l'app.
/// Qui si sceglie cosa mostra, quanto dura e in che lingua; si copia, si apre, si rinnova o si ritira.
class _MemoryDialog extends ConsumerStatefulWidget {
  const _MemoryDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_MemoryDialog> createState() => _MemoryDialogState();
}

class _MemoryDialogState extends ConsumerState<_MemoryDialog> {
  MemorySettings? _settings;
  bool _failed = false;
  bool _busy = false;

  /// Durata scelta; nulla = scadenza invariata (solo se il link c'è già).
  int? _days = 30;
  String _language = currentLanguage;
  MemoryOptions _options = const MemoryOptions();

  TripsRepository get _repository => ref.read(tripsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _apply(await _repository.memory(widget.trip.id));
    } on ApiException {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _apply(MemorySettings settings) {
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _failed = false;
      final link = settings.link;
      if (link != null) {
        _days = null;
        _language = link.language;
        _options = link.options;
      }
    });
  }

  Future<void> _run(Future<MemorySettings> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      _apply(await action());
      if (done != null && mounted) showMessage(context, done);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() =>
      _run(() => _repository.saveMemory(widget.trip.id, days: _days, language: _language, options: _options));

  Future<void> _regenerate() => _run(() => _repository.saveMemory(widget.trip.id, regenerate: true), done: l10n.memoryRegenerateHint);

  Future<void> _revoke() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.memoryRevokeConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.memoryRevoke)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _repository.deleteMemory(widget.trip.id), done: l10n.memoryRevoked);
    if (mounted) setState(() => _days = 30);
  }

  Future<void> _copy(MemoryLink link) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    if (mounted) showMessage(context, l10n.memoryCopied);
  }

  Future<void> _share(MemoryLink link) async {
    final shared = await ref.read(documentsPlatformProvider).share(link.url, subject: widget.trip.name);
    if (!shared && mounted) showMessage(context, l10n.exportFailed);
  }

  Future<void> _open(MemoryLink link) async {
    final opened = await ref.read(documentsPlatformProvider).open(Uri.parse(link.url));
    if (!opened && mounted) showMessage(context, l10n.exportFailed);
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final label = textTheme.titleSmall;
    final settings = _settings;
    final link = settings?.link;
    final enabled = !offline && !_busy;

    Widget option(String title, String? subtitle, bool value, MemoryOptions Function(bool) change) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: value,
          onChanged: enabled ? (v) => setState(() => _options = change(v)) : null,
        );

    final List<Widget> body;
    if (settings == null) {
      body = [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: _failed || offline ? Text(offline ? l10n.memoryOffline : l10n.memoryLoadFailed, style: muted) : const CircularProgressIndicator(),
          ),
        ),
      ];
    } else {
      body = [
        Text(l10n.memoryIntro, style: muted),
        const SizedBox(height: 16),
        if (link != null) ...[
          _LinkCard(
            link: link,
            enabled: enabled,
            onCopy: () => _copy(link),
            onShare: ref.watch(documentsPlatformProvider).canShare ? () => _share(link) : null,
            onOpen: () => _open(link),
            onRegenerate: _regenerate,
            onRevoke: _revoke,
          ),
          const SizedBox(height: 16),
        ],
        Text(link == null ? l10n.memoryLasts : l10n.memoryRenew, style: label),
        const SizedBox(height: 8),
        // Chip e non segmenti: con "Invariata" sono quattro scelte, che sul telefono vanno a capo intere.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final days in [if (link != null) null, ...settings.lifetimeDays])
              ChoiceChip(
                label: Text(days == null ? l10n.memoryKeepExpiry : days == 365 ? l10n.memoryYear : l10n.memoryDays(days)),
                selected: _days == days,
                onSelected: enabled ? (_) => setState(() => _days = days) : null,
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(l10n.memoryLanguage, style: label),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            for (final language in AppLanguage.values.skip(1)) ButtonSegment(value: language.name, label: Text(language.nativeName)),
          ],
          selected: {_language},
          onSelectionChanged: enabled ? (s) => setState(() => _language = s.single) : null,
        ),
        const SizedBox(height: 16),
        Text(l10n.memoryInclude, style: label),
        option(l10n.memoryMap, null, _options.includeMap, (v) => _options.copyWith(includeMap: v)),
        if (settings.photosAvailable) option(l10n.memoryPhotos, null, _options.includePhotos, (v) => _options.copyWith(includePhotos: v)),
        option(l10n.memoryParticipants, l10n.memoryParticipantsHint, _options.includeParticipants, (v) => _options.copyWith(includeParticipants: v)),
        option(l10n.memoryExpenses, l10n.memoryExpensesHint, _options.includeExpenses, (v) => _options.copyWith(includeExpenses: v)),
        option(l10n.memoryNotes, l10n.memoryNotesHint, _options.includeNotes, (v) => _options.copyWith(includeNotes: v)),
        option(l10n.memoryDiary, l10n.memoryDiaryHint, _options.includeDiary, (v) => _options.copyWith(includeDiary: v)),
        const SizedBox(height: 8),
        Text(offline ? l10n.memoryOffline : l10n.memoryPrivacy, style: muted),
      ];
    }

    return AlertDialog(
      title: Text(l10n.memoryTitle),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
        if (settings != null)
          FilledButton(onPressed: enabled ? _save : null, child: Text(link == null ? l10n.memoryCreate : l10n.memorySave)),
      ],
    );
  }
}

/// Il link già creato: indirizzo, scadenza e azioni.
class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.link,
    required this.enabled,
    required this.onCopy,
    required this.onShare,
    required this.onOpen,
    required this.onRegenerate,
    required this.onRevoke,
  });

  final MemoryLink link;
  final bool enabled;
  final VoidCallback onCopy;

  /// Nullo dove non c'è il menu di sistema (web).
  final VoidCallback? onShare;
  final VoidCallback onOpen;
  final VoidCallback onRegenerate;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final expires = link.expiresAt;
    final compact = TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.contour),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.link, size: 20, color: AppColors.water),
              const SizedBox(width: 8),
              // Riga intera per l'indirizzo: con le icone accanto sul telefono se ne leggeva solo l'inizio.
              Expanded(child: Text(link.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodyMedium)),
              const SizedBox(width: 8),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 2),
            child: Text(l10n.memoryExpires('${Fmt.longDate(expires)} ${expires.year}'),
                style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          ),
          // Bottoni stretti: sul telefono le icone stanno in una riga, "Nuovo link" e "Ritira il link" nell'altra.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(tooltip: l10n.memoryCopy, onPressed: onCopy, icon: const Icon(Icons.copy_outlined, size: 20)),
              if (onShare != null) IconButton(tooltip: l10n.memoryShare, onPressed: onShare, icon: const Icon(Icons.share_outlined, size: 20)),
              IconButton(tooltip: l10n.memoryOpen, onPressed: onOpen, icon: const Icon(Icons.open_in_new, size: 20)),
              TextButton.icon(style: compact, onPressed: enabled ? onRegenerate : null, icon: const Icon(Icons.autorenew, size: 18), label: Text(l10n.memoryRegenerate)),
              TextButton.icon(style: compact, onPressed: enabled ? onRevoke : null, icon: const Icon(Icons.link_off, size: 18), label: Text(l10n.memoryRevoke)),
            ],
          ),
        ],
      ),
    );
  }
}
