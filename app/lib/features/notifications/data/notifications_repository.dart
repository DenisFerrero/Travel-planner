import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../trips/data/trip_models.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) => NotificationsRepository(ref.watch(apiClientProvider)));

enum NotificationKind {
  tripChanged('TripChanged'),
  memberAdded('MemberAdded'),
  roleChanged('RoleChanged'),
  memberRemoved('MemberRemoved'),
  expenseAdded('ExpenseAdded'),
  expenseChanged('ExpenseChanged'),
  expenseDeleted('ExpenseDeleted'),
  settlementAdded('SettlementAdded'),
  attachmentAdded('AttachmentAdded'),
  tripDeleted('TripDeleted'),
  checklistAssigned('ChecklistAssigned'),
  budgetAlmostReached('BudgetAlmostReached'),
  budgetExceeded('BudgetExceeded'),
  proposalAdded('ProposalAdded'),
  proposalClosed('ProposalClosed'),
  diaryAdded('DiaryAdded'),
  rainExpected('RainExpected'),
  debtReminder('DebtReminder'),

  /// Ritardo di una tratta con biglietto, a chi la fa: minuti nell'importo, ora d'arrivo nel dettaglio, destinazione
  /// in [AppNotification.place].
  journeyDelayed('JourneyDelayed');

  const NotificationKind(this.apiName);

  final String apiName;

  static NotificationKind fromApi(String value) => values.firstWhere((k) => k.apiName == value, orElse: () => tripChanged);
}

/// Notifica nell'app. Il testo si compone qui, nella lingua dell'app.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.tripId,
    required this.tripName,
    required this.actorName,
    required this.count,
    required this.createdAt,
    required this.read,
    this.subject,
    this.detail,
    this.amountCents,
    this.currency,
    this.role,
    this.place,
  });

  final String id;
  final NotificationKind kind;

  /// Nullo se il viaggio è stato eliminato.
  final String? tripId;
  final String tripName;
  final String actorName;
  final String? subject;

  /// Secondo testo, es. l'opzione scelta di una proposta.
  final String? detail;
  final int? amountCents;
  final String? currency;
  final TripRole? role;

  /// Luogo citato (destinazione di uno spostamento in ritardo; assente se è la Casa).
  final String? place;
  final int count;
  final DateTime createdAt;
  final bool read;

  /// Si può aprire il viaggio (esiste ancora e si partecipa).
  bool get opensTrip => tripId != null && kind != NotificationKind.memberRemoved;

  AppNotification markedRead() => AppNotification(
        id: id, kind: kind, tripId: tripId, tripName: tripName, actorName: actorName, subject: subject, detail: detail,
        amountCents: amountCents, currency: currency, role: role, count: count, createdAt: createdAt, read: true, place: place,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] as String,
        kind: NotificationKind.fromApi(json['kind'] as String),
        tripId: json['tripId'] as String?,
        tripName: json['tripName'] as String,
        actorName: json['actorName'] as String,
        subject: json['subject'] as String?,
        detail: json['detail'] as String?,
        amountCents: json['amount'] == null ? null : ((json['amount'] as num) * 100).round(),
        currency: json['currency'] as String?,
        role: json['role'] == null ? null : TripRole.fromApi(json['role'] as String),
        place: json['place'] as String?,
        count: json['count'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        read: json['read'] as bool,
      );
}

class NotificationsPage {
  const NotificationsPage({required this.items, required this.unreadCount, required this.hasMore});

  final List<AppNotification> items;
  final int unreadCount;
  final bool hasMore;
}

class NotificationsRepository {
  NotificationsRepository(this._dio);

  final Dio _dio;

  /// Dalla più recente; [after] = ultima già ricevuta, per la pagina successiva.
  Future<NotificationsPage> list({AppNotification? after}) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/notifications', queryParameters: {
          if (after != null) 'before': after.createdAt.toUtc().toIso8601String(),
          if (after != null) 'beforeId': after.id,
        }));
    final data = response.data!;
    return NotificationsPage(
      items: [for (final item in data['items'] as List) AppNotification.fromJson(item as Map<String, dynamic>)],
      unreadCount: data['unreadCount'] as int,
      hasMore: data['hasMore'] as bool,
    );
  }

  Future<int> unreadCount() async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/notifications/unread'));
    return response.data!['count'] as int;
  }

  /// Segna come lette quelle indicate, quelle di un viaggio, oppure tutte; restituisce le non lette rimaste.
  Future<int> markRead({List<String>? ids, String? tripId}) async {
    final response = await callApi(() => _dio.post<Map<String, dynamic>>('/api/notifications/read', data: {
          'ids': ?ids,
          'tripId': ?tripId,
        }));
    return response.data!['count'] as int;
  }
}
