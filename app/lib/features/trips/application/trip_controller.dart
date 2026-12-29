import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

final tripControllerProvider = AsyncNotifierProvider.autoDispose.family<TripController, Trip, String>(TripController.new);

/// Versione del viaggio su cui si sta lavorando in una finestra aperta: si fissa quando la finestra mostra i dati, non
/// quando si salva, altrimenti si coprirebbe senza dirlo quello che un altro ha cambiato nel frattempo. Va avanti solo
/// dopo un salvataggio riuscito o dopo un conflitto segnalato (la persona ha letto l'avviso e salva di nuovo); non dopo
/// un altro errore.
class EditBase {
  EditBase(this._ref, this._tripId, {int? version}) : _version = version ?? _ref.read(tripControllerProvider(_tripId).notifier).baseVersion;

  final WidgetRef _ref;
  final String _tripId;
  int? _version;

  /// Come [TripController.mutate], con la versione da mandare al server.
  Future<String?> mutate(Future<Trip> Function(TripsRepository repository, int? baseVersion) action) async {
    final controller = _ref.read(tripControllerProvider(_tripId).notifier);
    final (error, conflict) = await controller._mutate((r) => action(r, _version));
    if (error == null || conflict) _version = controller.baseVersion ?? _version;
    return error;
  }
}

/// Stato del viaggio aperto. Ogni modifica sostituisce il viaggio con quello restituito dal server.
class TripController extends AsyncNotifier<Trip> {
  TripController(this.tripId);

  final String tripId;
  Future<void>? _reloading;

  TripsRepository get _repository => ref.read(tripsRepositoryProvider);

  @override
  Future<Trip> build() => ref.watch(tripsRepositoryProvider).get(tripId);

  /// Versione del viaggio che l'utente ha davanti: il server la usa per riconoscere le modifiche concorrenti.
  int? get baseVersion => state.value?.version;

  /// Ricarica il viaggio dopo una modifica fatta da altri, senza mostrare il caricamento.
  /// Ricariche ravvicinate si accodano in una sola.
  /// Con [force] vale anche una versione più bassa: dopo il ripristino di una copia del server le versioni tornano indietro.
  Future<void> reload({bool force = false}) => _reloading ??= _reload(force).whenComplete(() => _reloading = null);

  Future<void> _reload(bool force) async {
    try {
      final trip = await _repository.get(tripId);
      // Una risposta più vecchia di quanto già mostrato (es. arrivata dopo una propria modifica) si ignora.
      if (ref.mounted && (force || trip.version >= (state.value?.version ?? 0))) state = AsyncData(trip);
    } on ApiException {
      // Si riproverà al prossimo avviso; intanto resta il viaggio mostrato.
    }
  }

  /// Esegue una modifica; restituisce il messaggio d'errore da mostrare, oppure null.
  /// Se qualcun altro ha appena modificato lo stesso elemento (409), mostra subito i dati aggiornati.
  Future<String?> mutate(Future<Trip> Function(TripsRepository repository) action) async => (await _mutate(action)).$1;

  Future<(String? error, bool conflict)> _mutate(Future<Trip> Function(TripsRepository repository) action) async {
    try {
      state = AsyncData(await action(_repository));
      ref.invalidate(tripsProvider);
      // La pioggia sulle tappe dipende dagli orari, che una modifica può cambiare.
      ref.invalidate(tripWeatherProvider(tripId));
      return (null, false);
    } on ApiException catch (e) {
      final conflict = e.statusCode == 409;
      if (conflict) await reload(force: true);
      return (e.message, conflict);
    }
  }

  /// Annulla l'eliminazione di una tappa, anche se nel frattempo si è usciti dal viaggio (il messaggio resta in vista).
  Future<String?> undoDeleteStop(TripsRepository repository, String stopId) async {
    if (ref.mounted) return mutate((r) => r.restoreStop(tripId, stopId));
    try {
      await repository.restoreStop(tripId, stopId);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Riordino con trascinamento: la nuova posizione si vede subito e si annulla se il server rifiuta.
  Future<String?> reorderStop(TripDay day, int oldIndex, int newIndex) async {
    final current = state.value;
    if (current == null || oldIndex == newIndex) return null;

    final stops = [...day.stops];
    final stop = stops.removeAt(oldIndex);
    stops.insert(newIndex, stop);
    // Le tratte cambiano con il nuovo ordine: si nascondono finché il server non le ricalcola.
    state = AsyncData(_withDay(current, day.copyWith(stops: [for (final s in stops) s.withoutLeg()])));

    final error = await mutate((r) => r.moveStop(tripId, stop.id, position: newIndex));
    if (error != null && state.value?.version == current.version) state = AsyncData(current);
    return error;
  }

  /// Riordino di una lista con trascinamento: la nuova posizione si vede subito e si annulla se il server rifiuta.
  Future<String?> reorderChecklist(ChecklistKind kind, int oldIndex, int newIndex) async {
    final current = state.value;
    if (current == null || oldIndex == newIndex) return null;

    final items = current.checklistOf(kind);
    items.insert(newIndex, items.removeAt(oldIndex));
    final moved = {for (final (i, item) in items.indexed) item.id: i};
    state = AsyncData(_with(current, checklist: [
      for (final i in current.checklist)
        if (moved[i.id] case final position?)
          ChecklistItem(
              id: i.id, kind: i.kind, text: i.text, notes: i.notes, assignee: i.assignee, dueDate: i.dueDate, perPerson: i.perPerson,
              position: position, doneBy: i.doneBy, doneAt: i.doneAt, checkedBy: i.checkedBy)
        else
          i,
    ]));

    final error = await mutate((r) => r.reorderChecklist(tripId, kind, [for (final i in items) i.id]));
    if (error != null && state.value?.version == current.version) state = AsyncData(current);
    return error;
  }

  static Trip _withDay(Trip trip, TripDay day) => _with(trip, days: [for (final d in trip.days) d.id == day.id ? day : d]);

  static Trip _with(Trip trip, {List<TripDay>? days, List<ChecklistItem>? checklist}) => Trip(
        id: trip.id,
        name: trip.name,
        description: trip.description,
        startDate: trip.startDate,
        endDate: trip.endDate,
        timeZone: trip.timeZone,
        currency: trip.currency,
        role: trip.role,
        version: trip.version,
        members: trip.members,
        lodgings: trip.lodgings,
        expenses: trip.expenses,
        attachments: trip.attachments,
        checklist: checklist ?? trip.checklist,
        budget: trip.budget,
        proposals: trip.proposals,
        journeys: trip.journeys,
        journeyDefaults: trip.journeyDefaults,
        reviews: trip.reviews,
        diary: trip.diary,
        photosByPerson: trip.photosByPerson,
        debtReminderDays: trip.debtReminderDays,
        days: days ?? trip.days,
      );
}
