import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

final tripControllerProvider = AsyncNotifierProvider.autoDispose.family<TripController, Trip, String>(TripController.new);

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
  Future<void> reload() => _reloading ??= _reload().whenComplete(() => _reloading = null);

  Future<void> _reload() async {
    try {
      final trip = await _repository.get(tripId);
      // Una risposta più vecchia di quanto già mostrato (es. arrivata dopo una propria modifica) si ignora.
      if (ref.mounted && trip.version >= (state.value?.version ?? 0)) state = AsyncData(trip);
    } on ApiException {
      // Si riproverà al prossimo avviso; intanto resta il viaggio mostrato.
    }
  }

  /// Esegue una modifica; restituisce il messaggio d'errore da mostrare, oppure null.
  /// Se qualcun altro ha appena modificato lo stesso elemento (409), mostra subito i dati aggiornati.
  Future<String?> mutate(Future<Trip> Function(TripsRepository repository) action) async {
    try {
      state = AsyncData(await action(_repository));
      ref.invalidate(tripsProvider);
      // La pioggia sulle tappe dipende dagli orari, che una modifica può cambiare.
      ref.invalidate(tripWeatherProvider(tripId));
      return null;
    } on ApiException catch (e) {
      if (e.statusCode == 409) await reload();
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
    state = AsyncData(_withDay(
      current,
      TripDay(
        id: day.id,
        date: day.date,
        title: day.title,
        notes: day.notes,
        startTime: day.startTime,
        defaultMode: day.defaultMode,
        stops: [for (final s in stops) s.withoutLeg()],
        start: day.start,
        end: day.end,
        startSetting: day.startSetting,
        endSetting: day.endSetting,
        delay: day.delay,
        transfers: day.transfers,
        earliestStartMinute: day.earliestStartMinute,
        latestEndMinute: day.latestEndMinute,
      ),
    ));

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
        transfers: trip.transfers,
        reviews: trip.reviews,
        diary: trip.diary,
        photosByPerson: trip.photosByPerson,
        debtReminderDays: trip.debtReminderDays,
        days: days ?? trip.days,
      );
}
