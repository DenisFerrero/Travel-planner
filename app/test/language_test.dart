import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/formatting.dart';
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/leg_widgets.dart';

void main() {
  tearDown(() => applyLocale(const Locale('it')));

  test('C-100: giorno della settimana nella lingua dell’app', () {
    final saturday = DateTime(2027, 4, 10);
    expect(Fmt.weekdayShort(saturday), 'sab');
    applyLocale(const Locale('en'));
    expect(Fmt.weekdayShort(saturday), 'Sat');
  });

  test('C-100: il riepilogo dei mezzi pubblici, scritto in italiano dal server, segue la lingua dell’app', () {
    expect(transitSummary(TravelMode.transit, 'Bus 11, poi Treno R2'), 'Bus 11, poi Treno R2');

    applyLocale(const Locale('en'));
    expect(transitSummary(TravelMode.transit, 'Bus 11, poi Treno R2'), 'Bus 11, then Train R2');
    expect(transitSummary(TravelMode.transit, 'A piedi'), 'Walk');
    expect(transitSummary(TravelMode.transit, 'Funicolare Sassi, poi Tram 15'), 'Funicular Sassi, then Tram 15');
    // Per gli altri mezzi il riepilogo sono nomi di strade: restano come sono.
    expect(transitSummary(TravelMode.car, 'Corso Francia, poi Via Roma'), 'Corso Francia, poi Via Roma');
  });

  test('M21: in spagnolo date, numeri, importi e mezzi pubblici', () {
    applyLocale(const Locale('es'));
    expect(currentLanguage, 'es');
    expect(Fmt.shortDate(DateTime(2027, 4, 10)), 'sáb 10 abr');
    expect(Fmt.dateRange(DateTime(2027, 4, 28), DateTime(2027, 5, 3)), '28 abril – 3 mayo 2027');
    expect(Fmt.money(123450, 'EUR'), '1.234,50 €');
    expect(Fmt.distance(1200), '1,2 km');
    expect(transitSummary(TravelMode.transit, 'Bus 11, poi Treno R2'), isNot(contains('poi')));
  });

  test('M21: lingua del dispositivo', () {
    expect(resolveDeviceLocale(const [Locale('es', 'ES')]), const Locale('es'));
    expect(resolveDeviceLocale(const [Locale('fr'), Locale('es')]), const Locale('es'));
    expect(resolveDeviceLocale(const [Locale('fr')]), const Locale('en'));
  });
}
