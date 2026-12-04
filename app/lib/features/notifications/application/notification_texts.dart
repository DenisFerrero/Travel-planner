import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../trips/presentation/trip_screen.dart' show TripSection;
import '../data/notifications_repository.dart';

/// Testo della notifica nella lingua dell'app: lo stesso nell'elenco dell'app e nelle notifiche di Android.
String notificationText(AppNotification n) {
  // Nome vuoto: chi ha fatto la modifica ha poi eliminato l'account.
  final actor = n.actorName.isEmpty ? l10n.accountDeletedName : n.actorName;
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
    NotificationKind.rainExpected => l10n.notifRainExpected(_rainDay(n), n.detail ?? '', n.count),
    // Importo negativo: devi dare; positivo: devi ricevere.
    NotificationKind.debtReminder => (n.amountCents ?? 0) < 0
        ? l10n.notifDebtYouOwe(subject, _money(-(n.amountCents ?? 0), n.currency), n.count)
        : l10n.notifDebtOwedToYou(subject, _money(n.amountCents ?? 0, n.currency), n.count),
  };
}

String _money(int cents, String? currency) => currency == null ? '' : Fmt.money(cents, currency);

/// "oggi" o "domani" rispetto a quando è partito l'avviso, altrimenti la data (oggetto: yyyy-MM-dd).
String _rainDay(AppNotification n) {
  final date = DateTime.tryParse(n.subject ?? '');
  if (date == null) return '';
  final sent = DateTime(n.createdAt.year, n.createdAt.month, n.createdAt.day);
  return switch (DateTime(date.year, date.month, date.day).difference(sent).inDays) {
    0 => l10n.notifRainToday,
    1 => l10n.notifRainTomorrow,
    _ => Fmt.shortDate(date),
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
    NotificationKind.settlementAdded ||
    NotificationKind.debtReminder => '?section=${TripSection.budget.name}',
    NotificationKind.attachmentAdded => '?section=${TripSection.documents.name}',
    NotificationKind.proposalAdded || NotificationKind.proposalClosed => '?section=${TripSection.proposals.name}',
    NotificationKind.tripChanged || NotificationKind.diaryAdded => '?section=${TripSection.plan.name}',
    // Il programma della giornata con la pioggia.
    NotificationKind.rainExpected => '?section=${TripSection.plan.name}&date=${n.subject}',
    _ => '',
  };
  return '/trips/${n.tripId}$section';
}
