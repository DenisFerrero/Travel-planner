import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/weather_models.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Previsioni del viaggio di prova: primo giorno sereno, secondo (con la Terrazza del Pincio) piovoso.
final sampleForecast = TripWeather(available: true, days: [
  DayWeather(dayId: 'd-1', date: DateTime(2027, 4, 10), place: 'Colosseo', code: 0, temperatureMax: 22.4, temperatureMin: 12.6, precipitationProbability: 5),
  DayWeather(dayId: 'd-2', date: DateTime(2027, 4, 11), place: 'Musei Vaticani', code: 63, temperatureMax: 17.2, temperatureMin: 10.8, precipitationProbability: 80, precipitation: 7.2, windMax: 24),
  DayWeather(dayId: 'd-3', date: DateTime(2027, 4, 12), place: 'Colosseo', code: 2, temperatureMax: 19.5, temperatureMin: 11.1, precipitationProbability: 30),
]);

Future<void> openRome(WidgetTester tester, {TripWeather? forecast}) async {
  await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'),
      trips: FakeTripsRepository(forecast: forecast ?? sampleForecast));
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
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
    expect(find.text('Pioggia probabile: valuta di spostare la tappa all’aperto'), findsOneWidget);
  });

  testWidgets('senza previsioni (servizio spento o giornata lontana) non compare nulla', (tester) async {
    await openRome(tester, forecast: const TripWeather(available: false));

    expect(find.byKey(const Key('day-weather')), findsNothing);
    expect(find.textContaining('Meteo:'), findsNothing);
  });
}
