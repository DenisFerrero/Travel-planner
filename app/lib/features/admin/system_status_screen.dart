import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_shell.dart';
import 'system_status_repository.dart';

const _groups = ['server', 'access', 'services', 'jobs'];

Color statusColor(StatusLevel level) => switch (level) {
      StatusLevel.ok => AppColors.success,
      StatusLevel.warning => AppColors.trail,
      StatusLevel.error => AppColors.error,
      StatusLevel.off => AppColors.contour,
    };

IconData _statusIcon(StatusLevel level) => switch (level) {
      StatusLevel.ok => Icons.check_circle,
      StatusLevel.warning => Icons.warning_amber_rounded,
      StatusLevel.error => Icons.error,
      StatusLevel.off => Icons.remove_circle_outline,
    };

/// "Tutto funziona", oppure "1 problema, 2 avvisi".
String statusSummary(SystemStatus status) {
  final errors = status.count(StatusLevel.error);
  final warnings = status.count(StatusLevel.warning);
  if (errors == 0 && warnings == 0) return l10n.statusAllGood;
  return [if (errors > 0) l10n.statusProblems(errors), if (warnings > 0) l10n.statusWarnings(warnings)].join(', ');
}

/// Valore di un dato nella lingua dell'app; le date sono relative al momento del controllo.
String formatStatusFact(StatusFact fact, DateTime checkedAt) {
  // Migrazione "20261201114606_TripFoldersAndPhotos": il nome, poi la data al posto delle cifre.
  final migration = RegExp(r'^(\d{4})(\d{2})(\d{2})\d{6}_(.+)$').firstMatch(fact.value);
  if (fact.key == 'lastMigration' && migration != null) {
    final day = int.parse(migration[3]!);
    return '${migration[4]} ($day ${Fmt.monthShort(int.parse(migration[2]!))} ${migration[1]})';
  }
  switch (fact.kind) {
    case StatusFactKind.dateTime:
      final at = DateTime.tryParse(fact.value)?.toLocal();
      if (at == null) return fact.value;
      final sameDay = at.year == checkedAt.year && at.month == checkedAt.month && at.day == checkedAt.day;
      return sameDay ? '${Fmt.clock(at.hour * 60 + at.minute)} (${Fmt.ago(at, checkedAt)})' : Fmt.ago(at, checkedAt);
    case StatusFactKind.date:
      final date = DateTime.tryParse(fact.value);
      return date == null ? fact.value : '${date.day} ${Fmt.monthShort(date.month)} ${date.year}';
    case StatusFactKind.bytes:
      final bytes = int.tryParse(fact.value);
      return bytes == null ? fact.value : Fmt.fileSize(bytes);
    case StatusFactKind.bool:
      return fact.value == 'true' ? l10n.statusYes : l10n.statusNo;
    case StatusFactKind.duration:
      final seconds = int.tryParse(fact.value);
      return seconds == null ? fact.value : Fmt.duration(seconds ~/ 60);
    case StatusFactKind.text || StatusFactKind.count || StatusFactKind.url:
      return fact.value;
  }
}

/// Stato del server per l'amministratore: servizi, spazio, backup, lavori periodici e account.
class SystemStatusScreen extends ConsumerStatefulWidget {
  const SystemStatusScreen({super.key});

  @override
  ConsumerState<SystemStatusScreen> createState() => _SystemStatusScreenState();
}

class _SystemStatusScreenState extends ConsumerState<SystemStatusScreen> {
  bool _checking = false;

  Future<void> _recheck() async {
    setState(() => _checking = true);
    await ref.read(systemStatusProvider.notifier).recheck();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(systemStatusProvider);
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final busy = _checking || status.isLoading;
    final icon = busy
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.refresh);

    return PageScaffold(
      title: l10n.statusTitle,
      action: compact
          ? IconButton.filledTonal(key: const Key('status-recheck'), tooltip: l10n.statusRecheck, onPressed: busy ? null : _recheck, icon: icon)
          : FilledButton.tonalIcon(key: const Key('status-recheck'), onPressed: busy ? null : _recheck, icon: icon, label: Text(l10n.statusRecheck)),
      child: switch (status) {
        AsyncValue(:final value?) => _StatusView(status: value),
        AsyncValue(:final error?) => Align(
            alignment: Alignment.topLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error.toString(), style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.error)),
                const SizedBox(height: 12),
                TextButton(onPressed: busy ? null : _recheck, child: Text(l10n.commonRetry)),
              ],
            ),
          ),
        _ => const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator()),
      },
    );
  }
}

class _StatusView extends StatelessWidget {
  const _StatusView({required this.status});

  final SystemStatus status;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _OverallBanner(status: status),
        for (final group in _groups)
          if (status.items.any((i) => i.group == group)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 28, 0, 12),
              child: Text(l10n.statusGroup(group), style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            _ItemGrid(items: [for (final item in status.items) if (item.group == group) item], checkedAt: status.checkedAt),
          ],
      ],
    );
  }
}

class _OverallBanner extends StatelessWidget {
  const _OverallBanner({required this.status});

  final SystemStatus status;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = statusColor(status.overall);
    return Container(
      key: const Key('status-overall'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(_statusIcon(status.overall), color: color, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(statusSummary(status), style: textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  l10n.statusCheckedAt(Fmt.clock(status.checkedAt.hour * 60 + status.checkedAt.minute)),
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Due colonne sugli schermi larghi, una sul telefono.
class _ItemGrid extends StatelessWidget {
  const _ItemGrid({required this.items, required this.checkedAt});

  final List<StatusItem> items;
  final DateTime checkedAt;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 16.0;
      final columns = constraints.maxWidth >= 760 ? 2 : 1;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final item in items) SizedBox(width: width, child: _ItemCard(item: item, checkedAt: checkedAt))],
      );
    });
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.checkedAt});

  final StatusItem item;
  final DateTime checkedAt;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final off = item.level == StatusLevel.off;
    final stateColor = switch (item.level) {
      StatusLevel.error => AppColors.error,
      StatusLevel.warning => AppColors.attention,
      _ => AppColors.muted,
    };
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    return Container(
      key: Key('status-${item.key}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.contour),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(level: item.level),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.statusItem(item.key),
                  style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: off ? AppColors.muted : null),
                ),
              ),
              if (item.latencyMs != null)
                Text(l10n.statusLatency(item.latencyMs!), style: textTheme.labelSmall?.copyWith(color: AppColors.muted)),
            ],
          ),
          // Gli account non hanno uno stato: contano solo i numeri.
          if (item.state != 'info') ...[
            const SizedBox(height: 4),
            Text(l10n.statusState(item.state), style: textTheme.bodyMedium?.copyWith(color: stateColor)),
          ],
          if (item.error != null) ...[
            const SizedBox(height: 6),
            SelectableText(item.error!, style: textTheme.bodySmall?.copyWith(color: stateColor)),
          ],
          if (item.facts.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final fact in item.facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: compact ? 130 : 190,
                      child: Text(l10n.statusFact(fact.key), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(formatStatusFact(fact, checkedAt), style: textTheme.bodySmall)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.level, this.size = 12});

  final StatusLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(level);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: level == StatusLevel.off ? null : color,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
    );
  }
}

/// Riquadro in cima alla pagina Utenti: riepilogo dello stato e accesso alla pagina completa.
class SystemStatusCard extends ConsumerWidget {
  const SystemStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final status = ref.watch(systemStatusProvider);
    final (level, summary) = switch (status) {
      AsyncValue(:final value?) => (value.overall, statusSummary(value)),
      AsyncValue(hasError: true) => (StatusLevel.error, l10n.statusUnavailable),
      _ => (StatusLevel.off, l10n.statusUsersCardHint),
    };
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(side: BorderSide(color: AppColors.contour), borderRadius: BorderRadius.circular(8)),
      child: InkWell(
        key: const Key('status-card'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.go('/admin/status'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.monitor_heart_outlined, color: AppColors.ink),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.statusTitle, style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        StatusDot(level: level, size: 10),
                        const SizedBox(width: 8),
                        Flexible(child: Text(summary, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
