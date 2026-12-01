import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/device_platform.dart';
import '../../core/l10n.dart';
import '../../core/offline/connectivity.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../trips/presentation/documents_view.dart';
import 'calendar_feed_repository.dart';

Future<void> showCalendarFeedDialog(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _CalendarFeedDialog());

/// Calendario in abbonamento: un link personale con tutti i viaggi, da aggiungere una volta al calendario
/// (Google, Apple, Outlook, Thunderbird), che lo riscarica da solo. Qui si crea, si copia, si rinnova o si ritira.
class _CalendarFeedDialog extends ConsumerStatefulWidget {
  const _CalendarFeedDialog();

  @override
  ConsumerState<_CalendarFeedDialog> createState() => _CalendarFeedDialogState();
}

class _CalendarFeedDialogState extends ConsumerState<_CalendarFeedDialog> {
  /// Il link, una volta letto dal server; [_loaded] distingue "nessun link" da "non ancora letto".
  Uri? _url;
  bool _loaded = false;
  bool _failed = false;
  bool _busy = false;

  CalendarFeedRepository get _repository => ref.read(calendarFeedRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final url = await _repository.get();
      if (!mounted) return;
      setState(() {
        _url = url;
        _loaded = true;
        _failed = false;
      });
    } on ApiException {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _run(Future<Uri?> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      final url = await action();
      if (!mounted) return;
      setState(() => _url = url);
      if (done != null) showMessage(context, done);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() => _run(_repository.create);

  /// Un link cambiato o ritirato va riaggiunto in ogni calendario: meglio chiedere prima.
  Future<bool> _confirm(String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(action)),
          ],
        ),
      ) ==
      true;

  Future<void> _regenerate() async {
    if (!await _confirm(l10n.calendarFeedRegenerateConfirm, l10n.memoryRegenerate) || !mounted) return;
    await _run(_repository.create, done: l10n.memoryRegenerateHint);
  }

  Future<void> _revoke() async {
    if (!await _confirm(l10n.calendarFeedRevokeConfirm, l10n.memoryRevoke) || !mounted) return;
    await _run(() async {
      await _repository.revoke();
      return null;
    }, done: l10n.memoryRevoked);
  }

  Future<void> _copy(Uri url) async {
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (mounted) showMessage(context, l10n.memoryCopied);
  }

  Future<void> _share(Uri url) async {
    final shared = await ref.read(documentsPlatformProvider).share(url.toString(), subject: l10n.calendarFeedTitle);
    if (!shared && mounted) showMessage(context, l10n.exportFailed);
  }

  Future<void> _open(Uri url) async {
    final opened = await ref.read(documentsPlatformProvider).open(url);
    if (!opened && mounted) showMessage(context, l10n.exportFailed);
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final url = _url;
    final enabled = !offline && !_busy;

    final List<Widget> body;
    if (!_loaded) {
      body = [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: _failed || offline
                ? Text(offline ? l10n.calendarFeedOffline : l10n.calendarFeedLoadFailed, style: muted)
                : const CircularProgressIndicator(),
          ),
        ),
      ];
    } else {
      body = [
        Text(l10n.calendarFeedIntro, style: muted),
        const SizedBox(height: 16),
        if (url != null) ...[
          _FeedCard(
            url: url,
            enabled: enabled,
            onCopy: () => _copy(url),
            onShare: ref.watch(documentsPlatformProvider).canShare ? () => _share(url) : null,
            onRegenerate: _regenerate,
            onRevoke: _revoke,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _open(googleCalendarUrl(url)),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.calendarFeedGoogle),
              ),
              // Su Android nessuna app del calendario accetta i link webcal: lì si usa Google Calendar dal computer.
              if (!isAndroidDevice)
                OutlinedButton.icon(
                  onPressed: () => _open(webcalUrl(url)),
                  icon: const Icon(Icons.event_repeat_outlined, size: 18),
                  label: Text(l10n.calendarFeedOpen),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l10n.calendarFeedHowTitle, style: textTheme.titleSmall),
          const SizedBox(height: 6),
          for (final line in [l10n.calendarFeedHowGoogle, l10n.calendarFeedHowApple, l10n.calendarFeedHowOther])
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(line, style: textTheme.bodyMedium)),
          const SizedBox(height: 4),
        ],
        Text(offline ? l10n.calendarFeedOffline : l10n.calendarFeedPrivacy, style: muted),
      ];
    }

    return AlertDialog(
      title: Text(l10n.calendarFeedTitle),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
        if (_loaded && url == null) FilledButton(onPressed: enabled ? _create : null, child: Text(l10n.calendarFeedCreate)),
      ],
    );
  }
}

/// Il link già creato: indirizzo e azioni, come per la pagina ricordo.
class _FeedCard extends StatelessWidget {
  const _FeedCard({
    required this.url,
    required this.enabled,
    required this.onCopy,
    required this.onShare,
    required this.onRegenerate,
    required this.onRevoke,
  });

  final Uri url;
  final bool enabled;
  final VoidCallback onCopy;

  /// Nullo dove non c'è il menu di sistema (web).
  final VoidCallback? onShare;
  final VoidCallback onRegenerate;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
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
              Icon(Icons.event_repeat_outlined, size: 20, color: AppColors.water),
              const SizedBox(width: 8),
              Expanded(child: Text(url.toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium)),
              const SizedBox(width: 8),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(tooltip: l10n.memoryCopy, onPressed: onCopy, icon: const Icon(Icons.copy_outlined, size: 20)),
              if (onShare != null) IconButton(tooltip: l10n.memoryShare, onPressed: onShare, icon: const Icon(Icons.share_outlined, size: 20)),
              TextButton.icon(style: compact, onPressed: enabled ? onRegenerate : null, icon: const Icon(Icons.autorenew, size: 18), label: Text(l10n.memoryRegenerate)),
              TextButton.icon(style: compact, onPressed: enabled ? onRevoke : null, icon: const Icon(Icons.link_off, size: 18), label: Text(l10n.memoryRevoke)),
            ],
          ),
        ],
      ),
    );
  }
}
