import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/features/trips/application/trip_controller.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';
import 'package:travel_planner/features/trips/presentation/trip_form_dialog.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';

void main() {
  // R3-01 e R3-13: la versione si leggeva al salvataggio, o andava avanti dopo un errore o un'altra azione nella stessa
  // finestra: "Salva" copriva in silenzio la modifica di un altro.
  testWidgets('la versione di una finestra aperta è quella dei dati mostrati', (tester) async {
    final repository = FakeTripsRepository();
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      overrides: [tripsRepositoryProvider.overrideWithValue(repository)],
      child: Consumer(builder: (context, r, _) {
        ref = r;
        r.watch(tripControllerProvider('t-1'));
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();
    final day = ref.read(tripControllerProvider('t-1')).value!.days.first;
    final opened = repository.version;
    final base = EditBase(ref, 't-1');

    // Un altro cambia il viaggio mentre la finestra è aperta, e l'app si aggiorna.
    repository.remoteRenameDay(day.id, 'Cambiata da Marco');
    await ref.read(tripControllerProvider('t-1').notifier).reload();
    expect(ref.read(tripControllerProvider('t-1').notifier).baseVersion, greaterThan(opened));

    final sent = <int?>[];
    Future<String?> save([ApiException? failure]) => base.mutate((r, version) async {
          sent.add(version);
          if (failure != null) throw failure;
          return r.get('t-1');
        });
    await save(ApiException('Il titolo è troppo lungo', statusCode: 400));
    await save(ApiException('Marco ha appena modificato', statusCode: 409));
    await save();
    expect(sent, [opened, opened, repository.version], reason: 'avanti solo dopo il conflitto segnalato');
  });

  test('accorciando il viaggio si vedono anche le notti che si tagliano', () {
    final json = tripJson()
      ..['startDate'] = '2027-04-10'
      ..['endDate'] = '2027-04-13'
      ..['lodgings'] = [
        for (final (id, checkIn, nights) in [('l-1', '2027-04-10', 3), ('l-2', '2027-04-13', 1)])
          {'id': id, 'name': 'Hotel', 'latitude': 41.9, 'longitude': 12.5, 'checkIn': checkIn, 'nights': nights},
      ];
    final trip = Trip.fromJson(json);
    final removed = RemovedDays.of(trip, DateTime(2027, 4, 10), DateTime(2027, 4, 11));
    expect((removed.lodgings, removed.cutLodgings, removed.hasLosses), (1, 1, true));
    final fits = RemovedDays.of(trip, DateTime(2027, 4, 10), DateTime(2027, 4, 12));
    expect((fits.lodgings, fits.cutLodgings), (1, 0), reason: 'tre notti dal 10: si riparte il 13');
  });
}
