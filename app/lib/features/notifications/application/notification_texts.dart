import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../trips/presentation/trip_screen.dart' show TripSection;
import '../data/notifications_repository.dart';

/// Testo della notifica nella lingua dell'app: lo stesso nell'elenco dell'app e nelle notifiche di Android.
String notificationText(AppNotification n) {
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
    NotificationKind.diaryAdded => l10n.notifDiaryAdded(actor, n.count),
  };
}

/// Dove porta la notifica: il viaggio, nella sezione giusta (una voce assegnata nelle liste, un avviso del budget
/// nelle spese, una proposta nelle proposte); l'elenco delle notifiche se il viaggio non si può aprire.
String notificationRoute(AppNotification n) {
  if (!n.opensTrip) return '/notifications';
  final section = switch (n.kind) {
    NotificationKind.checklistAssigned => '?section=${TripSection.lists.name}',
    NotificationKind.budgetAlmostReached ||
    NotificationKind.budgetExceeded ||
    NotificationKind.expenseAdded ||
    NotificationKind.expenseChanged ||
    NotificationKind.expenseDeleted ||
    NotificationKind.settlementAdded => '?section=${TripSection.budget.name}',
    NotificationKind.attachmentAdded => '?section=${TripSection.documents.name}',
    NotificationKind.proposalAdded || NotificationKind.proposalClosed => '?section=${TripSection.proposals.name}',
    NotificationKind.tripChanged || NotificationKind.diaryAdded => '?section=${TripSection.plan.name}',
    _ => '',
  };
  return '/trips/${n.tripId}$section';
}
