import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

/// Ora fissa delle notifiche finte (e dei loro tempi relativi nei golden).
final notificationsNow = DateTime(2027, 4, 2, 18, 30);

/// Notifiche finte: con [sample] quelle del viaggio di prova "Roma in primavera".
class FakeNotificationsRepository implements NotificationsRepository {
  FakeNotificationsRepository({bool sample = false}) {
    if (sample) items.addAll(_sample());
  }

  final items = <AppNotification>[];
  final readRequests = <({List<String>? ids, String? tripId})>[];

  static List<AppNotification> _sample() => [
        AppNotification(
          id: 'n-1', kind: NotificationKind.tripChanged, tripId: 't-roma', tripName: 'Roma in primavera', actorName: 'Anna Verdi',
          count: 3, createdAt: notificationsNow.subtract(const Duration(minutes: 12)), read: false,
        ),
        AppNotification(
          id: 'n-2', kind: NotificationKind.expenseAdded, tripId: 't-roma', tripName: 'Roma in primavera', actorName: 'Marco Rossi',
          subject: 'Cena a Trastevere', amountCents: 8640, currency: 'EUR', count: 1,
          createdAt: notificationsNow.subtract(const Duration(hours: 3)), read: false,
        ),
        AppNotification(
          id: 'n-3', kind: NotificationKind.attachmentAdded, tripId: 't-roma', tripName: 'Roma in primavera', actorName: 'Anna Verdi',
          subject: 'Biglietti Musei Vaticani.pdf', count: 1, createdAt: DateTime(2027, 4, 1, 21, 5), read: true,
        ),
        AppNotification(
          id: 'n-4', kind: NotificationKind.memberAdded, tripId: 't-roma', tripName: 'Roma in primavera', actorName: 'Marco Rossi',
          role: TripRole.editor, count: 1, createdAt: DateTime(2027, 3, 20, 9, 15), read: true,
        ),
      ];

  int get _unread => items.where((n) => !n.read).length;

  @override
  Future<NotificationsPage> list({AppNotification? after}) async {
    final start = after == null ? 0 : items.indexWhere((n) => n.id == after.id) + 1;
    return NotificationsPage(items: items.sublist(start), unreadCount: _unread, hasMore: false);
  }

  @override
  Future<int> unreadCount() async => _unread;

  @override
  Future<int> markRead({List<String>? ids, String? tripId}) async {
    readRequests.add((ids: ids, tripId: tripId));
    for (var i = 0; i < items.length; i++) {
      final n = items[i];
      final matches = (ids == null || ids.contains(n.id)) && (tripId == null || n.tripId == tripId);
      if (matches) items[i] = n.markedRead();
    }
    return _unread;
  }
}
