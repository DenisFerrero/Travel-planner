import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/data/weather_models.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Previsioni del viaggio di prova: primo giorno sereno, secondo piovoso dalle 14 (sulla Terrazza del Pincio).
final sampleForecast = TripWeather(available: true, days: [
  DayWeather(dayId: 'd-1', date: DateTime(2027, 4, 10), place: 'Colosseo', code: 0, temperatureMax: 22.4, temperatureMin: 12.6, precipitationProbability: 5, rain: const []),
  DayWeather(dayId: 'd-2', date: DateTime(2027, 4, 11), place: 'Musei Vaticani', code: 63, temperatureMax: 17.2, temperatureMin: 10.8, precipitationProbability: 80, precipitation: 7.2, windMax: 24,
      rain: const [StopRain(stopId: 's-6', name: 'Terrazza del Pincio', fromMinute: 14 * 60, probability: 85, precipitation: 2.4)]),
  DayWeather(dayId: 'd-3', date: DateTime(2027, 4, 12), place: 'Colosseo', code: 2, temperatureMax: 19.5, temperatureMin: 11.1, precipitationProbability: 30, rain: const []),
]);

/// Come [sampleForecast], ma senza la previsione oraria: si avvisa per tutta la giornata.
final dailyOnlyForecast = TripWeather(available: true, days: [
  for (final d in sampleForecast.days)
    DayWeather(dayId: d.dayId, date: d.date, place: d.place, code: d.code, temperatureMax: d.temperatureMax, temperatureMin: d.temperatureMin,
        precipitationProbability: d.precipitationProbability, precipitation: d.precipitation, windMax: d.windMax),
]);

Future<FakeTripsRepository> openRome(WidgetTester tester, {TripWeather? forecast, Size size = desktopSize, TripRole role = TripRole.owner}) async {
  final trips = FakeTripsRepository(forecast: forecast ?? sampleForecast, role: role);
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  return trips;
}

void main() {
  test('i codici WMO diventano il tempo previsto', () {
    expect(
      [0, 1, 3, 45, 53, 65, 81, 73, 86, 96].map(WeatherKind.fromCode),
      [
        WeatherKind.clear, WeatherKind.partlyCloudy, WeatherKind.cloudy, WeatherKind.fog, WeatherKind.drizzle,
        WeatherKind.rain, WeatherKind.showers, WeatherKind.snow, WeatherKind.snow, WeatherKind.thunderstorm,
      ],
    );
  });

  test('legge la risposta del server', () {
    final weather = TripWeather.fromJson({
      'available': true,
      'source': 'Open-Meteo.com',
      'days': [
        {'dayId': 'd-1', 'date': '2027-04-10', 'place': 'Colosseo', 'code': 61, 'temperatureMax': 18.0, 'temperatureMin': 9.5,
         'precipitationProbability': null, 'precipitation': 5.0, 'windMax': 10.0},
      ],
    });

    final day = weather.forDay('d-1')!;
    expect(day.kind, WeatherKind.rain);
    expect(day.likelyRain, isTrue);
    expect(day.summary, 'Pioggia 18°/10°');
    expect(weather.forDay('d-2'), isNull);
  });

  testWidgets('ogni giornata mostra la sua previsione e la fonte', (tester) async {
    await openRome(tester);

    expect(find.text('Sereno 22°/13°'), findsOneWidget);
    expect(find.text('Meteo: Open-Meteo.com'), findsOneWidget);
    // Niente pioggia: nessun avviso per le tappe all'aperto.
    expect(find.byKey(const Key('day-weather-warning')), findsNothing);

    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();
    expect(find.text('Pioggia 17°/11°, pioggia 80%'), findsOneWidget);
    // Dalla previsione oraria: piove solo sulla tappa all'aperto, e da che ora.
    expect(find.text('Pioggia dalle 14:00 sulla tappa all’aperto'), findsOneWidget);
    expect(find.byKey(const Key('stop-rain-s-6')), findsOneWidget);
    expect(find.text('Pioggia 85% dalle 14:00'), findsOneWidget);
    expect(find.byKey(const Key('stop-rain-s-5')), findsNothing);
  });

  testWidgets('senza la previsione oraria si avvisa per le tappe all’aperto della giornata piovosa', (tester) async {
    await openRome(tester, forecast: dailyOnlyForecast);
    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();

    expect(find.text('Pioggia probabile: valuta di spostare la tappa all’aperto'), findsOneWidget);
    expect(find.byKey(const Key('stop-rain-s-6')), findsNothing);
  });

  testWidgets('la pioggia propone le giornate vicine senza pioggia e le scambia', (tester) async {
    final trips = await openRome(tester);
    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('day-rain-options')));
    await tester.pumpAndSettle();
    expect(find.text('Pioggia prevista'), findsOneWidget);
    expect(find.byKey(const Key('rain-stop-s-6')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('rain-stop-s-6')), matching: find.textContaining('\nPioggia 85% dalle 14:00')), findsOneWidget);
    // Sabato sereno e lunedì poco nuvoloso, entrambi a un giorno di distanza.
    expect(find.byKey(const Key('dry-day-d-1')), findsOneWidget);
    expect(find.byKey(const Key('dry-day-d-3')), findsOneWidget);

    await tester.tap(find.byKey(const Key('swap-d-3')));
    await tester.pumpAndSettle();
    expect(find.text('Scambiare le giornate?'), findsOneWidget);
    // Musei Vaticani alle 10 e Pincio alle 13:30: orari fissi da ricontrollare.
    expect(find.text('2 tappe hanno un orario fisso (prenotazioni?): controlla che valgano anche nell’altro giorno.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('swap-confirm')));
    await tester.pumpAndSettle();

    expect(trips.swaps, [('d-2', 'd-3')]);
    expect(find.text('Giornate scambiate'), findsOneWidget);
    expect(find.text('Pioggia prevista'), findsNothing);
    // La domenica ora è libera, il programma è passato a lunedì.
    expect(find.byKey(const Key('stop-rain-s-6')), findsNothing);
    await tester.tap(find.text('lun 12 apr'));
    await tester.pumpAndSettle();
    expect(find.text('Vaticano e Prati'), findsWidgets);
  });

  testWidgets('chi può solo guardare vede la pioggia ma non scambia le giornate', (tester) async {
    await openRome(tester, role: TripRole.viewer);
    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-swap')), findsNothing);

    await tester.tap(find.byKey(const Key('day-rain-options')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dry-day-d-1')), findsOneWidget);
    expect(find.byKey(const Key('swap-d-1')), findsNothing);
  });

  testWidgets('si può scambiare una giornata con un’altra anche senza meteo', (tester) async {
    final trips = await openRome(tester, forecast: const TripWeather(available: false));

    await tester.tap(find.byKey(const Key('day-swap')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swap-with-d-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swap-confirm')));
    await tester.pumpAndSettle();

    expect(trips.swaps, [('d-1', 'd-2')]);
    expect(find.text('Vaticano e Prati'), findsWidgets);
  });

  testWidgets('una tappa si segna all’aperto per gli avvisi di pioggia', (tester) async {
    final trips = await openRome(tester);
    expect((await trips.get('t-roma')).days[0].stops[0].outdoor, isFalse);

    await tester.tap(find.text('Colosseo').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('stop-outdoor')));
    await tester.tap(find.byKey(const Key('stop-outdoor')));
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect((await trips.get('t-roma')).days[0].stops[0].outdoor, isTrue);
  });

  testWidgets('senza previsioni (servizio spento o giornata lontana) non compare nulla', (tester) async {
    await openRome(tester, forecast: const TripWeather(available: false));

    expect(find.byKey(const Key('day-weather')), findsNothing);
    expect(find.textContaining('Meteo:'), findsNothing);
  });
}
