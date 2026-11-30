import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/feedback.dart';
import '../../trips/presentation/trip_screen.dart' show TripSection;
import '../application/unread_notifications.dart';
import '../data/notifications_repository.dart';

/// Ora corrente per i tempi relativi ("12 min fa"); fissa nei test.
final notificationsClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Notifiche dell'utente, dalla più recente. Toccandone una si segna come letta e si apre il viaggio.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _items = <AppNotification>[];
  var _hasMore = false;
  var _loading = true;
  var _loadingMore = false;
  String? _error;

  NotificationsRepository get _repository => ref.read(notificationsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final page = await _repository.list(after: more && _items.isNotEmpty ? _items.last : null);
      if (!mounted) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll(page.items);
        _hasMore = page.hasMore;
      });
      ref.read(unreadNotificationsProvider.notifier).set(page.unreadCount);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _markRead(List<AppNotification> items) async {
    final unread = [for (final n in items) if (!n.read) n.id];
    if (unread.isEmpty) return;
    try {
      final count = await _repository.markRead(ids: unread);
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _items.length; i++) {
          if (unread.contains(_items[i].id)) _items[i] = _items[i].markedRead();
        }
      });
      ref.read(unreadNotificationsProvider.notifier).set(count);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _open(AppNotification notification) async {
    await _markRead([notification]);
    if (!notification.opensTrip || !mounted) return;
    // Una voce assegnata si apre direttamente nelle liste, un avviso del budget nelle spese, una proposta nelle proposte.
    final section = switch (notification.kind) {
      NotificationKind.checklistAssigned => '?section=${TripSection.lists.name}',
      NotificationKind.budgetAlmostReached || NotificationKind.budgetExceeded => '?section=${TripSection.budget.name}',
      NotificationKind.proposalAdded || NotificationKind.proposalClosed => '?section=${TripSection.proposals.name}',
      _ => '',
    };
    context.go('/trips/${notification.tripId}$section');
  }

  @override
  Widget build(BuildContext context) {
    final anyUnread = _items.any((n) => !n.read);
    final now = ref.watch(notificationsClockProvider)();
    return PageScaffold(
      title: l10n.notificationsTitle,
      action: !anyUnread
          ? null
          : MediaQuery.sizeOf(context).width < Breakpoints.medium
              ? IconButton(
                  key: const Key('mark-all-read'),
                  tooltip: l10n.notificationsMarkAllRead,
                  onPressed: () => _markRead(_items),
                  icon: const Icon(Icons.done_all),
                )
              : TextButton.icon(
                  key: const Key('mark-all-read'),
                  onPressed: () => _markRead(_items),
                  icon: const Icon(Icons.done_all),
                  label: Text(l10n.notificationsMarkAllRead),
                ),
      child: _loading
          ? const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator())
          : _error != null
              ? LoadError(message: _error!, onRetry: _load)
              : _items.isEmpty
                  ? EmptyState(icon: Icons.notifications_none, title: l10n.notificationsEmptyTitle, message: l10n.notificationsEmptyBody)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 32),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _items.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: _loadingMore
                                    ? const CircularProgressIndicator()
                                    : OutlinedButton(onPressed: () => _load(more: true), child: Text(l10n.notificationsLoadMore)),
                              ),
                            );
                          }
                          return Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: _NotificationTile(notification: _items[index], now: now, onTap: () => _open(_items[index])),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification, required this.now, required this.onTap});

  final AppNotification notification;
  final DateTime now;
  final VoidCallback onTap;

  static IconData _icon(NotificationKind kind) => switch (kind) {
        NotificationKind.tripChanged => Icons.edit_calendar_outlined,
        NotificationKind.memberAdded || NotificationKind.roleChanged => Icons.group_add_outlined,
        NotificationKind.memberRemoved => Icons.group_remove_outlined,
        NotificationKind.expenseAdded || NotificationKind.expenseChanged || NotificationKind.expenseDeleted => Icons.receipt_long_outlined,
        NotificationKind.settlementAdded => Icons.handshake_outlined,
        NotificationKind.attachmentAdded => Icons.description_outlined,
        NotificationKind.tripDeleted => Icons.delete_outline,
        NotificationKind.checklistAssigned => Icons.checklist,
        NotificationKind.budgetAlmostReached || NotificationKind.budgetExceeded => Icons.savings_outlined,
        NotificationKind.proposalAdded || NotificationKind.proposalClosed => Icons.how_to_vote_outlined,
      };

  /// Testo della notifica nella lingua dell'app.
  static String text(AppNotification n) {
    final actor = n.actorName;
    final subject = n.subject ?? '';
    final amount = n.amountCents == null || n.currency == null ? '' : Fmt.money(n.amountCents!, n.currency!);
    return switch (n.kind) {
      NotificationKind.tripChanged => l10n.notifTripChanged(actor, n.count),
      NotificationKind.memberAdded => l10n.notifMemberAdded(actor, n.role?.label ?? ''),
      NotificationKind.roleChanged => l10n.notifRoleChanged(actor, n.role?.label ?? ''),
      NotificationKind.memberRemoved => l10n.notifMemberRemoved(actor),
      NotificationKind.expenseAdded => l10n.notifExpenseAdded(actor, subject, amount),
      NotificationKind.expenseChanged => l10n.notifExpenseChanged(actor, subject, amount),
      NotificationKind.expenseDeleted => l10n.notifExpenseDeleted(actor, subject),
      NotificationKind.settlementAdded => l10n.notifSettlementAdded(actor, subject, amount),
      NotificationKind.attachmentAdded => l10n.notifAttachmentAdded(actor, subject),
      NotificationKind.tripDeleted => l10n.notifTripDeleted(actor),
      NotificationKind.checklistAssigned => l10n.notifChecklistAssigned(actor, subject),
      NotificationKind.budgetAlmostReached => l10n.notifBudgetAlmostReached(amount),
      NotificationKind.budgetExceeded => l10n.notifBudgetExceeded(amount),
      NotificationKind.proposalAdded => l10n.notifProposalAdded(actor, subject),
      NotificationKind.proposalClosed => l10n.notifProposalClosed(actor, subject, n.detail ?? ''),
    };
  }

  /// "adesso", "12 min fa", "3 h fa", "ieri, 18:40", "sab 28 nov, 18:40".
  static String when(DateTime at, DateTime now) {
    final minutes = now.difference(at).inMinutes;
    final time = Fmt.clock(at.hour * 60 + at.minute);
    if (minutes < 1) return l10n.notifJustNow;
    if (minutes < 60) return l10n.notifMinutesAgo(minutes);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    if (day == today) return l10n.notifHoursAgo(minutes ~/ 60);
    if (today.difference(day).inDays == 1) return l10n.notifYesterday(time);
    return '${Fmt.shortDate(at)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final unread = !notification.read;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.contour))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_icon(notification.kind), color: unread ? AppColors.water : AppColors.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text(notification), style: textTheme.bodyLarge?.copyWith(fontWeight: unread ? FontWeight.w600 : FontWeight.w400)),
                  const SizedBox(height: 4),
                  Text(
                    '${notification.tripName} · ${when(notification.createdAt, now)}',
                    style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                key: const Key('unread-dot'),
                margin: const EdgeInsets.only(left: 8, top: 6),
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: AppColors.trail, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}
