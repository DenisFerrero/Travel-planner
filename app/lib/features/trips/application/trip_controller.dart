import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

final tripControllerProvider = AsyncNotifierProvider.autoDispose.family<TripController, Trip, String>(TripController.new);

/// Stato del viaggio aperto. Ogni modifica sostituisce il viaggio con quello restituito dal server.
class TripController extends AsyncNotifier<Trip> {
  TripController(this.tripId);

  final String tripId;

  TripsRepository get _repository => ref.read(tripsRepositoryProvider);

  @override
  Future<Trip> build() => ref.watch(tripsRepositoryProvider).get(tripId);

  /// Esegue una modifica; restituisce il messaggio d'errore da mostrare, oppure null.
  Future<String?> mutate(Future<Trip> Function(TripsRepository repository) action) async {
    try {
      state = AsyncData(await action(_repository));
      ref.invalidate(tripsProvider);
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
    state = AsyncData(_withDay(
      current,
      TripDay(id: day.id, date: day.date, title: day.title, notes: day.notes, startTime: day.startTime, defaultMode: day.defaultMode, stops: [for (final s in stops) s.withoutLeg()]),
    ));

    final error = await mutate((r) => r.moveStop(tripId, stop.id, position: newIndex));
    if (error != null) state = AsyncData(current);
    return error;
  }

  static Trip _withDay(Trip trip, TripDay day) => Trip(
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
        days: [for (final d in trip.days) d.id == day.id ? day : d],
      );
}
