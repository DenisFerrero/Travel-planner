import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';

/// Viaggio citato nell'anteprima dell'eliminazione.
class DeletionTrip {
  const DeletionTrip({required this.id, required this.name});

  final String id;
  final String name;

  factory DeletionTrip.fromJson(Map<String, dynamic> json) => DeletionTrip(id: json['id'] as String, name: json['name'] as String);
}

/// Partecipante che può diventare proprietario di un viaggio.
class HandOverCandidate {
  const HandOverCandidate({required this.userId, required this.displayName});

  final String userId;
  final String displayName;
}

/// Viaggio condiviso di cui la persona è l'unica proprietaria: passa a [suggestedOwnerId] o a un altro scelto.
class HandOverTrip extends DeletionTrip {
  const HandOverTrip({required super.id, required super.name, required this.candidates, required this.suggestedOwnerId});

  final List<HandOverCandidate> candidates;
  final String suggestedOwnerId;

  factory HandOverTrip.fromJson(Map<String, dynamic> json) => HandOverTrip(
        id: json['id'] as String,
        name: json['name'] as String,
        candidates: [
          for (final c in json['candidates'] as List)
            HandOverCandidate(userId: (c as Map<String, dynamic>)['userId'] as String, displayName: c['displayName'] as String),
        ],
        suggestedOwnerId: json['suggestedOwnerId'] as String,
      );
}

/// Saldo non chiuso in un viaggio condiviso, in centesimi della valuta del viaggio (positivo = deve ricevere).
class OpenBalance {
  const OpenBalance({required this.tripName, required this.balanceCents, required this.currency});

  final String tripName;
  final int balanceCents;
  final String currency;

  factory OpenBalance.fromJson(Map<String, dynamic> json) => OpenBalance(
        tripName: json['tripName'] as String,
        balanceCents: ((json['balance'] as num) * 100).round(),
        currency: json['currency'] as String,
      );
}

/// Cosa succede eliminando l'account (vedi AccountDeletionService nel server).
class AccountDeletionPreview {
  const AccountDeletionPreview({
    required this.displayName,
    required this.email,
    this.tripsToDelete = const [],
    this.tripsToHandOver = const [],
    this.tripsToLeave = const [],
    this.openBalances = const [],
    this.sharedPhotos = 0,
    this.photosEnabled = false,
    this.places = 0,
    this.manageUrl,
    this.accessGroup = 'travel-planner',
    this.blocked = false,
  });

  final String displayName;
  final String email;
  final List<DeletionTrip> tripsToDelete;
  final List<HandOverTrip> tripsToHandOver;
  final List<DeletionTrip> tripsToLeave;
  final List<OpenBalance> openBalances;
  final int sharedPhotos;
  final bool photosEnabled;
  final int places;
  final String? manageUrl;
  final String accessGroup;

  /// Account bloccato dalla pagina Utenti: il blocco resta anche dopo l'eliminazione.
  final bool blocked;

  factory AccountDeletionPreview.fromJson(Map<String, dynamic> json) => AccountDeletionPreview(
        displayName: json['displayName'] as String,
        email: json['email'] as String,
        tripsToDelete: [for (final t in json['tripsToDelete'] as List) DeletionTrip.fromJson(t as Map<String, dynamic>)],
        tripsToHandOver: [for (final t in json['tripsToHandOver'] as List) HandOverTrip.fromJson(t as Map<String, dynamic>)],
        tripsToLeave: [for (final t in json['tripsToLeave'] as List) DeletionTrip.fromJson(t as Map<String, dynamic>)],
        openBalances: [for (final b in json['openBalances'] as List) OpenBalance.fromJson(b as Map<String, dynamic>)],
        sharedPhotos: json['sharedPhotos'] as int,
        photosEnabled: json['photosEnabled'] as bool,
        places: json['places'] as int,
        manageUrl: json['manageUrl'] as String?,
        accessGroup: json['accessGroup'] as String,
        blocked: json['blocked'] as bool? ?? false,
      );
}

final accountDataRepositoryProvider = Provider<AccountDataRepository>((ref) => AccountDataRepository(ref.watch(apiClientProvider)));

/// "Esporta i miei dati" ed eliminazione dell'account: il proprio ([userId] nullo) o, per l'amministratore, di un altro.
class AccountDataRepository {
  AccountDataRepository(this._dio);

  final Dio _dio;

  /// Link temporaneo all'archivio ZIP, da aprire nel browser.
  Future<Uri> exportLink() async {
    final response = await callApi(() => _dio.post<Map<String, dynamic>>('/api/me/export/link'));
    return Uri.parse('$apiBaseUrl${response.data!['url']}');
  }

  String _base(String? userId) => userId == null ? '/api/me' : '/api/admin/users/$userId';

  Future<AccountDeletionPreview> preview({String? userId}) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('${_base(userId)}/deletion'));
    return AccountDeletionPreview.fromJson(response.data!);
  }

  Future<void> delete({String? userId, required String confirmation, required Map<String, String> newOwners, required bool deletePhotos}) =>
      callApi(() => _dio.post<void>('${_base(userId)}/delete', data: {
            'confirmation': confirmation,
            'newOwners': newOwners,
            'deletePhotos': deletePhotos,
          }));
}
