import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/ids.dart';
import '../../../core/map/basemap.dart';
import '../../../core/map/regions.dart';
import '../../../core/offline/offline_interceptor.dart';
import 'exchange_rate_models.dart';
import 'photo_models.dart';
import 'history_models.dart';
import 'trip_models.dart';
import 'weather_models.dart';

final tripsRepositoryProvider = Provider<TripsRepository>((ref) => TripsRepository(ref.watch(apiClientProvider)));

final routingStatusProvider = FutureProvider.autoDispose<RoutingStatus>((ref) => ref.watch(tripsRepositoryProvider).routingStatus());

/// Mappa indicata dal server.
final mapConfigProvider = FutureProvider<MapConfig>((ref) => ref.watch(tripsRepositoryProvider).mapConfig());

/// Basemap vettoriale del server (nullo se non configurato: si usano i tile raster).
final basemapConfigProvider = FutureProvider<BasemapConfig?>((ref) async => (await ref.watch(mapConfigProvider.future)).basemap);

/// Zone coperte dall'installazione (percorsi reali, mappa dettagliata); vuoto se il server non ne dichiara.
final regionsProvider = FutureProvider<List<CoverageRegion>>((ref) => ref.watch(tripsRepositoryProvider).regions());

/// Previsioni delle giornate; nullo se non arrivano (il meteo è un di più e non deve dare errori).
final tripWeatherProvider = FutureProvider.autoDispose.family<TripWeather?, String>((ref, tripId) async {
  try {
    return await ref.watch(tripsRepositoryProvider).weather(tripId);
  } catch (_) {
    return null;
  }
});

/// Foto dell'album Immich del viaggio.
final tripPhotosProvider = FutureProvider.autoDispose.family<TripPhotos, String>((ref, tripId) => ref.watch(tripsRepositoryProvider).photos(tripId));

/// Le modifiche restituiscono il viaggio completo aggiornato, già con gli orari ricalcolati.
class TripsRepository {
  TripsRepository(this._dio);

  final Dio _dio;

  Future<List<TripSummary>> list() async {
    final response = await callApi(() => _dio.get('/api/trips'));
    return [for (final item in response.data as List) TripSummary.fromJson(item as Map<String, dynamic>)];
  }

  Future<Trip> get(String id) async => _trip(await callApi(() => _dio.get('/api/trips/$id')));

  Future<Trip> create({required String name, required DateTime startDate, required DateTime endDate}) async =>
      _trip(await callApi(() => _dio.post('/api/trips', data: {
            'name': name,
            'startDate': Fmt.isoDate(startDate),
            'endDate': Fmt.isoDate(endDate),
          })));

  /// Nuovo viaggio con lo stesso programma (giornate, tappe, pernottamenti) da [startDate]; ne restituisce la copia.
  Future<Trip> copyTrip(String tripId, {required String name, required DateTime startDate}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/copy', data: {'name': name, 'startDate': Fmt.isoDate(startDate)})));

  /// Aggiunge le tappe di una giornata in fondo a un'altra (anche di un altro viaggio); restituisce il viaggio di destinazione.
  Future<Trip> copyDay(String tripId, String dayId, String targetTripId, String targetDayId) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/days/$dayId/copy', data: {'targetTripId': targetTripId, 'targetDayId': targetDayId})));

  /// [confirmRemovedDays]: chi accorcia il viaggio ha visto cosa si perde con le giornate tolte; senza, il server
  /// rifiuta se hanno diario, note o collegamenti (campo `confirmRemovedDays`).
  Future<Trip> update(Trip trip, {required String name, required DateTime startDate, required DateTime endDate, bool confirmRemovedDays = false, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/${trip.id}', data: {
            'name': name,
            'description': trip.description,
            'startDate': Fmt.isoDate(startDate),
            'endDate': Fmt.isoDate(endDate),
            'timeZone': trip.timeZone,
            'currency': trip.currency,
            if (confirmRemovedDays) 'confirmRemovedDays': true,
            'baseVersion': ?baseVersion,
          })));

  Future<void> delete(String id) => callApi(() => _dio.delete('/api/trips/$id'));

  /// [start] e [end] nulli = partenza e arrivo invariati.
  /// [baseVersion] (anche nelle altre modifiche): versione del viaggio su cui l'utente ha lavorato; se nel frattempo
  /// qualcun altro ha cambiato lo stesso elemento il server rifiuta con 409.
  Future<Trip> updateDay(String tripId, String dayId,
          {String? title, String? notes, required String startTime, TravelMode? defaultMode, AnchorSetting? start, AnchorSetting? end, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.patch('/api/trips/$tripId/days/$dayId', data: {
            'title': title,
            'notes': notes,
            'startTime': startTime,
            'defaultMode': ?defaultMode?.apiName,
            'start': ?start?.toJson(),
            'end': ?end?.toJson(),
            'baseVersion': ?baseVersion,
          })));

  /// Ritardo del gruppo per la giornata, dalla tappa [fromStopId] in poi (0 minuti = in orario).
  Future<Trip> setDelay(String tripId, String dayId, {required String fromStopId, required int minutes}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/days/$dayId/delay', data: {'fromStopId': fromStopId, 'minutes': minutes})));

  /// "Siamo in orario": gli orari tornano quelli del programma.
  Future<Trip> clearDelay(String tripId, String dayId) async => _trip(await callApi(() => _dio.delete('/api/trips/$tripId/days/$dayId/delay')));

  /// Nuovo pernottamento da un luogo salvato.
  Future<Trip> createLodging(String tripId, {required String placeId, String? name, required DateTime checkIn, required int nights, String? notes}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/lodgings', data: {
            'placeId': placeId,
            'name': name,
            'checkIn': Fmt.isoDate(checkIn),
            'nights': nights,
            'notes': notes,
          })));

  /// [placeId] nullo = stesso luogo di prima.
  Future<Trip> updateLodging(String tripId, String lodgingId,
          {String? placeId, required String name, required DateTime checkIn, required int nights, String? notes, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/lodgings/$lodgingId', data: {
            'placeId': ?placeId,
            'name': name,
            'checkIn': Fmt.isoDate(checkIn),
            'nights': nights,
            'notes': notes,
            'baseVersion': ?baseVersion,
          })));

  Future<Trip> deleteLodging(String tripId, String lodgingId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/lodgings/$lodgingId')));

  /// Nuovo spostamento con le prime tratte; gli id li sceglie l'app, così una richiesta ripetuta non crea doppioni.
  Future<Trip> createJourney(String tripId, {required String id, String? title, DateTime? date, List<JourneyLegDraft> legs = const []}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/journeys', data: {
            'id': id,
            'title': title,
            'date': date == null ? null : isoDate(date),
            'legs': [for (final l in legs) {'id': newId(), ...l.toJson()}],
          })));

  /// Dati generali dello spostamento (titolo, note, giorno senza biglietti, ritrovo).
  Future<Trip> updateJourney(String tripId, String journeyId,
          {String? title, String? notes, DateTime? date, String? meetingNote, String? meetingTime, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journeys/$journeyId', data: {
            'title': title,
            'notes': notes,
            'date': date == null ? null : isoDate(date),
            'meetingNote': meetingNote,
            'meetingTime': meetingTime,
            'baseVersion': ?baseVersion,
          })));

  Future<Trip> deleteJourney(String tripId, String journeyId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/journeys/$journeyId')));

  /// Aggiunge una tratta nella posizione indicata (null = in fondo).
  Future<Trip> addJourneyLeg(String tripId, String journeyId, JourneyLegDraft draft, {int? position}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/journeys/$journeyId/legs', data: {'id': newId(), ...draft.toJson(), 'position': position})));

  Future<Trip> updateJourneyLeg(String tripId, String journeyId, String legId, JourneyLegDraft draft, {int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journeys/$journeyId/legs/$legId', data: {...draft.toJson(), 'baseVersion': ?baseVersion})));

  Future<Trip> moveJourneyLeg(String tripId, String journeyId, String legId, int position) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/journeys/$journeyId/legs/$legId/move', data: {'position': position})));

  Future<Trip> deleteJourneyLeg(String tripId, String journeyId, String legId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/journeys/$journeyId/legs/$legId')));

  /// Ritardo annunciato di una tratta con biglietto (negativo = in anticipo, 0 = in orario): il server ricalcola e avvisa
  /// chi fa la tratta.
  Future<Trip> setJourneyLegDelay(String tripId, String journeyId, String legId, int minutes) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journeys/$journeyId/legs/$legId/delay', data: {'minutes': minutes})));

  /// Passo fatto (o non più) da [userId] in Oggi; con l'ora di adesso, che conta anche se parte più tardi dalla coda.
  Future<Trip> setJourneyLegDone(String tripId, String journeyId, String legId, {required String userId, required bool done}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journeys/$journeyId/legs/$legId/progress',
          data: {'done': done, 'at': DateTime.now().toUtc().toIso8601String(), 'userId': userId})));

  /// Bozza del ritorno di uno spostamento con l'id [id], nel giorno [date] (null = ultimo del viaggio).
  Future<Trip> reverseJourney(String tripId, String journeyId, {required String id, DateTime? date, TicketTimes? times, String? number}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/journeys/$journeyId/reverse', data: {
            'id': id,
            'date': date == null ? null : isoDate(date),
            'departureTime': times?.departureTime,
            'arrivalDate': times == null ? null : isoDate(times.arrivalDate),
            'arrivalTime': times?.arrivalTime,
            'number': number,
          })));

  /// Posizione del blocco nella giornata: dopo la tappa [afterStopId] (null = in cima); [dayId] null = predefinita.
  Future<Trip> placeJourney(String tripId, String journeyId, {String? dayId, String? afterStopId}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journeys/$journeyId/placement', data: {'dayId': dayId, 'afterStopId': afterStopId})));

  /// Anticipi degli spostamenti del viaggio.
  Future<Trip> setJourneyDefaults(String tripId, JourneyDefaults defaults) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/journey-defaults', data: defaults.toJson())));

  /// Imposta il budget previsto; null (o vuoto) lo toglie.
  Future<Trip> setBudget(String tripId, TripBudget? budget, {int? baseVersion}) async => _trip(await callApi(
      () => _dio.put('/api/trips/$tripId/budget', data: {...?budget?.toJson(), 'baseVersion': ?baseVersion})));

  /// Nuova spesa con un id generato qui: se la richiesta parte di nuovo (es. dalla coda offline) non si duplica.
  /// Chi deve collegarle qualcosa subito dopo (es. la foto dello scontrino) passa il proprio [id].
  /// Per un rimborso [baseVersion] è la versione dei conti da cui è calcolato: se intanto un altro ne ha segnato uno tra
  /// le stesse persone il server lo rifiuta.
  Future<Trip> createExpense(String tripId, ExpenseDraft draft, {String? id, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/expenses', data: {'id': id ?? newId(), ...draft.toJson(), 'baseVersion': ?baseVersion})));

  Future<Trip> updateExpense(String tripId, String expenseId, ExpenseDraft draft, {int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/expenses/$expenseId', data: {...draft.toJson(), 'baseVersion': ?baseVersion})));

  Future<Trip> deleteExpense(String tripId, String expenseId, {int? baseVersion}) async => _trip(await callApi(() => _dio.delete(
      '/api/trips/$tripId/expenses/$expenseId',
      options: baseVersion == null ? null : Options(headers: {baseVersionHeader: '$baseVersion'}))));

  /// Nuova voce delle liste con un id generato qui: se la richiesta parte di nuovo (es. dalla coda offline) non si duplica.
  Future<Trip> createChecklistItem(String tripId, ChecklistDraft draft, {String? id}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/checklist', data: {'id': id ?? newId(), ...draft.toJson()})));

  /// Più voci insieme (es. da una lista modello), ognuna con il suo id: il server salta quelle che ci sono già.
  Future<Trip> createChecklistItems(String tripId, List<ChecklistDraft> drafts) async => _trip(await callApi(
      () => _dio.post('/api/trips/$tripId/checklist/batch', data: {'items': [for (final d in drafts) {'id': newId(), ...d.toJson()}]})));

  Future<Trip> updateChecklistItem(String tripId, String itemId, ChecklistDraft draft, {int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/checklist/$itemId', data: {...draft.toJson(), 'baseVersion': ?baseVersion})));

  Future<Trip> deleteChecklistItem(String tripId, String itemId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/checklist/$itemId')));

  /// Spunta (o toglie la spunta) di [userId], che è sempre l'utente collegato.
  Future<Trip> setChecklistDone(String tripId, String itemId, String userId, bool done) async {
    final path = '/api/trips/$tripId/checklist/$itemId/done/$userId';
    return _trip(await callApi(() => done ? _dio.put(path) : _dio.delete(path)));
  }

  /// Nuova proposta con un id generato qui (come le opzioni): un nuovo invio dalla coda offline non la duplica.
  Future<Trip> createProposal(String tripId, ProposalDraft draft, {String? id}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/proposals', data: {'id': id ?? newId(), ...draft.toJson()})));

  Future<Trip> updateProposal(String tripId, String proposalId, ProposalDraft draft, {int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/proposals/$proposalId', data: {...draft.toJson(), 'baseVersion': ?baseVersion})));

  Future<Trip> deleteProposal(String tripId, String proposalId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/proposals/$proposalId')));

  Future<Trip> addProposalOption(String tripId, String proposalId, ProposalOptionDraft option) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/proposals/$proposalId/options', data: option.toJson())));

  Future<Trip> deleteProposalOption(String tripId, String proposalId, String optionId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/proposals/$proposalId/options/$optionId')));

  /// Voti di [userId], che è sempre l'utente collegato: sostituiscono i precedenti (vuoto = nessun voto).
  Future<Trip> voteProposal(String tripId, String proposalId, String userId, List<String> optionIds) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/proposals/$proposalId/votes/$userId', data: {'optionIds': optionIds})));

  Future<Trip> closeProposal(String tripId, String proposalId, String optionId) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/proposals/$proposalId/close', data: {'optionId': optionId})));

  Future<Trip> reopenProposal(String tripId, String proposalId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/proposals/$proposalId/close')));

  /// L'opzione scelta diventa una tappa di [dayId] (null = la giornata della proposta).
  Future<Trip> addProposalStop(String tripId, String proposalId, {String? dayId}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/proposals/$proposalId/stop', data: {'dayId': dayId})));

  /// "Ci siamo stati" su una tappa (spunta del gruppo, per chi modifica).
  Future<Trip> setStopVisited(String tripId, String stopId, bool visited) async {
    final path = '/api/trips/$tripId/stops/$stopId/visit';
    return _trip(await callApi(() => visited ? _dio.put(path) : _dio.delete(path)));
  }

  /// Voto (1-5) e frase di [userId], che è sempre l'utente collegato.
  Future<Trip> setStopReview(String tripId, String stopId, String userId, {required int rating, String? comment}) async => _trip(
      await callApi(() => _dio.put('/api/trips/$tripId/stops/$stopId/reviews/$userId', data: {'rating': rating, 'comment': comment})));

  Future<Trip> deleteStopReview(String tripId, String stopId, String userId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/stops/$stopId/reviews/$userId')));

  /// Voce nuova del diario con un id generato qui: un nuovo invio dalla coda offline non la duplica. [userId] (l'utente
  /// collegato) serve solo a mostrarla offline: il server usa sempre chi fa la richiesta.
  Future<Trip> createDiaryEntry(String tripId, String dayId, String userId, String text, {String? id}) async => _trip(await callApi(
      () => _dio.post('/api/trips/$tripId/diary', data: {'id': id ?? newId(), 'dayId': dayId, 'text': text, 'userId': userId})));

  Future<Trip> updateDiaryEntry(String tripId, String entryId, String text) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/diary/$entryId', data: {'text': text})));

  Future<Trip> deleteDiaryEntry(String tripId, String entryId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/diary/$entryId')));

  Future<Trip> reorderChecklist(String tripId, ChecklistKind kind, List<String> itemIds) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/checklist/order', data: {'kind': kind.apiName, 'itemIds': itemIds})));

  /// [id]: identificativo dato dal dispositivo (la coda offline lo tiene con il file): se la risposta si perde e il
  /// caricamento riparte, il server non crea un secondo allegato.
  Future<Trip> uploadAttachment(String tripId, {required List<int> bytes, required String fileName, AttachmentLinks links = AttachmentLinks.none, String? id}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/attachments',
          data: FormData.fromMap({
            'file': MultipartFile.fromBytes(bytes, filename: fileName),
            'attachmentId': id ?? newId(),
            for (final e in links.toJson().entries) if (e.value != null) e.key: e.value,
          }))));

  Future<Trip> updateAttachmentLinks(String tripId, String attachmentId, AttachmentLinks links) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/attachments/$attachmentId', data: links.toJson())));

  Future<Trip> deleteAttachment(String tripId, String attachmentId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/attachments/$attachmentId')));

  /// Indirizzo temporaneo (pochi minuti) per aprire il file nel browser o scaricarlo.
  Future<Uri> attachmentUrl(String tripId, String attachmentId, {bool download = false}) async {
    final response = await callApi(() => _dio.post<Map<String, dynamic>>('/api/trips/$tripId/attachments/$attachmentId/link'));
    final url = Uri.parse('$apiBaseUrl${response.data!['url']}');
    return download ? url.replace(queryParameters: {...url.queryParameters, 'download': 'true'}) : url;
  }

  /// Indirizzo temporaneo del viaggio esportato: [format] = ics (calendario), gpx (tracce) o pdf (programma).
  Future<Uri> exportUrl(String tripId, String format) async {
    final response = await callApi(() => _dio.post<Map<String, dynamic>>('/api/trips/$tripId/export/$format/link'));
    return Uri.parse('$apiBaseUrl${response.data!['url']}');
  }

  /// [mode] nullo = mezzo predefinito della giornata; [option] = alternativa scelta;
  /// [via] = punti di passaggio [lat, lon] (nullo = invariati, vuoto = nessuno).
  Future<Trip> updateLeg(String tripId, String stopId, {TravelMode? mode, int? option, List<List<double>>? via, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/stops/$stopId/leg', data: {
            'mode': mode?.apiName,
            'option': ?option,
            'via': ?via?.map((p) => {'latitude': p[0], 'longitude': p[1]}).toList(),
            'baseVersion': ?baseVersion,
          })));

  /// Proposta di ordine migliore per la giornata; non modifica nulla.
  /// [keepFirst] nullo = come decide il server (sì se la giornata non ha un punto di partenza).
  Future<OptimizationResult> optimizeDay(String tripId, String dayId, {bool? keepFirst, bool keepLast = false}) async {
    final response = await callApi(() => _dio.post<Map<String, dynamic>>('/api/trips/$tripId/days/$dayId/optimize', data: {
          'keepFirst': ?keepFirst,
          'keepLast': keepLast,
        }));
    return OptimizationResult.fromJson(response.data!);
  }

  /// Applica un nuovo ordine completo delle tappe.
  Future<Trip> reorderDay(String tripId, String dayId, List<String> stopIds) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/days/$dayId/order', data: {'stopIds': stopIds})));

  Future<TripPhotos> photos(String tripId) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/trips/$tripId/photos'));
    return TripPhotos.fromJson(response.data!, apiBaseUrl);
  }

  /// Ogni quanti giorni ricordare i propri conti aperti a viaggio finito (0 = mai). Si può cambiare anche offline.
  Future<Trip> setDebtReminders(String tripId, int days) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/debt-reminders', data: {'days': days})));

  /// Galleria delle foto per persona o per giornata: impostazione del viaggio, per tutto il gruppo.
  Future<Trip> setPhotoGrouping(String tripId, {required bool byPerson}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/photo-grouping', data: {'byPerson': byPerson})));

  /// Carica una foto o un video nell'album del viaggio (che il server crea al primo caricamento): dai byte o, su
  /// Android, da un file del dispositivo ([path]), letto a pezzi durante l'invio.
  Future<void> uploadPhoto(String tripId, {List<int>? bytes, String? path, required String fileName, DateTime? modifiedAt}) =>
      callApi(() async => _dio.post('/api/trips/$tripId/photos',
          data: FormData.fromMap({
            'file': path != null ? await MultipartFile.fromFile(path, filename: fileName) : MultipartFile.fromBytes(bytes!, filename: fileName),
            if (modifiedAt != null) 'modifiedAt': modifiedAt.toUtc().toIso8601String(),
          }),
          // Un video può arrivare a 300 MB: anche con la rete del telefono lenta c'è il tempo di inviarlo.
          options: Options(sendTimeout: const Duration(minutes: 30), receiveTimeout: const Duration(minutes: 5))));

  Future<TripWeather> weather(String tripId) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/trips/$tripId/weather'));
    return TripWeather.fromJson(response.data!);
  }

  /// Cambio suggerito (BCE) da [from] a [to] alla data della spesa; null se il server non ne ha uno.
  Future<ExchangeRateSuggestion?> exchangeRate(String from, String to, DateTime date) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/exchange-rates',
        queryParameters: {'from': from, 'to': to, 'date': Fmt.isoDate(date)}));
    return ExchangeRateSuggestion.fromJson(response.data!);
  }

  Future<RoutingStatus> routingStatus() async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/routing/status'));
    return RoutingStatus.fromJson(response.data!);
  }

  Future<MapConfig> mapConfig() async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/map'));
    return MapConfig.fromJson(response.data!, apiBaseUrl);
  }

  Future<List<CoverageRegion>> regions() async {
    final response = await callApi(() => _dio.get<List<dynamic>>('/api/regions'));
    return [for (final item in response.data!) CoverageRegion.fromJson(item as Map<String, dynamic>)];
  }

  /// [position] assente = in fondo alla giornata.
  Future<Trip> addStopFromPlace(String tripId, String dayId, String placeId, {int? position}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/days/$dayId/stops', data: {'placeId': placeId, 'position': ?position})));

  Future<Trip> updateStop(String tripId, String stopId,
          {required String name, required int durationMinutes, String? fixedTime, String? notes, String? openingHours, bool? outdoor, int? baseVersion}) async =>
      _trip(await callApi(() => _dio.put('/api/trips/$tripId/stops/$stopId', data: {
            'name': name,
            'durationMinutes': durationMinutes,
            'fixedTime': fixedTime,
            'notes': notes,
            'openingHours': openingHours,
            'outdoor': ?outdoor,
            'baseVersion': ?baseVersion,
          })));

  /// Scambia il programma di due giornate (tappe, titolo, note, ora di partenza): serve il server.
  Future<Trip> swapDays(String tripId, String dayId, String otherDayId, {int? baseVersion}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/days/$dayId/swap', data: {'otherDayId': otherDayId, 'baseVersion': ?baseVersion})));

  Future<Trip> moveStop(String tripId, String stopId, {String? dayId, int? position}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/stops/$stopId/move', data: {
            'dayId': ?dayId,
            'position': ?position,
          })));

  Future<Trip> deleteStop(String tripId, String stopId) async =>
      _trip(await callApi(() => _dio.delete('/api/trips/$tripId/stops/$stopId')));

  /// Rimette una tappa eliminata; [dayId] solo se la sua giornata non c'è più.
  Future<Trip> restoreStop(String tripId, String stopId, {String? dayId}) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/stops/$stopId/restore', data: {'dayId': ?dayId})));

  /// Chi ha cambiato che cosa, dalla modifica più recente; [before] per la pagina dopo.
  Future<HistoryPage> history(String tripId, {int? before}) async {
    final response = await callApi(() => _dio.get<Map<String, dynamic>>('/api/trips/$tripId/history', queryParameters: {'before': ?before}));
    return HistoryPage.fromJson(response.data!);
  }

  Future<List<DeletedStop>> deletedStops(String tripId) async {
    final response = await callApi(() => _dio.get<List<dynamic>>('/api/trips/$tripId/deleted-stops'));
    return [for (final s in response.data!) DeletedStop.fromJson(s as Map<String, dynamic>)];
  }

  Future<Trip> addMember(String tripId, String email, TripRole role) async =>
      _trip(await callApi(() => _dio.post('/api/trips/$tripId/members', data: {'email': email, 'role': role.apiName})));

  Future<Trip> changeMemberRole(String tripId, String userId, TripRole role) async =>
      _trip(await callApi(() => _dio.patch('/api/trips/$tripId/members/$userId', data: {'role': role.apiName})));

  Future<void> removeMember(String tripId, String userId) => callApi(() => _dio.delete('/api/trips/$tripId/members/$userId'));

  Trip _trip(Response<dynamic> response) => Trip.fromJson(response.data as Map<String, dynamic>);
}

final tripsProvider = FutureProvider.autoDispose<List<TripSummary>>((ref) => ref.watch(tripsRepositoryProvider).list());
