import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import 'trip_models.dart';

/// Tempo previsto, raggruppando i codici meteo WMO restituiti da Open-Meteo.
enum WeatherKind {
  clear(Icons.wb_sunny_outlined),
  partlyCloudy(Icons.filter_drama_outlined),
  cloudy(Icons.cloud_outlined),
  fog(Icons.foggy),
  drizzle(Icons.grain),
  rain(Icons.water_drop_outlined),
  showers(Icons.umbrella_outlined),
  snow(Icons.ac_unit),
  thunderstorm(Icons.thunderstorm_outlined);

  const WeatherKind(this.icon);

  final IconData icon;

  static WeatherKind fromCode(int code) => switch (code) {
        0 => clear,
        1 || 2 => partlyCloudy,
        45 || 48 => fog,
        >= 51 && <= 57 => drizzle,
        >= 61 && <= 67 => rain,
        >= 71 && <= 77 || 85 || 86 => snow,
        >= 80 && <= 82 => showers,
        >= 95 => thunderstorm,
        _ => cloudy,
      };

  String get label => switch (this) {
        clear => l10n.weatherClear,
        partlyCloudy => l10n.weatherPartlyCloudy,
        cloudy => l10n.weatherCloudy,
        fog => l10n.weatherFog,
        drizzle => l10n.weatherDrizzle,
        rain => l10n.weatherRain,
        showers => l10n.weatherShowers,
        snow => l10n.weatherSnow,
        thunderstorm => l10n.weatherThunderstorm,
      };
}

/// Pioggia prevista mentre si visita una tappa all'aperto: da [fromMinute] (minuti dalla mezzanotte della giornata),
/// con la probabilità più alta e i millimetri delle ore della visita.
class StopRain {
  const StopRain({required this.stopId, required this.name, required this.fromMinute, required this.probability, this.precipitation = 0});

  final String stopId;
  final String name;
  final int fromMinute;
  final int probability;
  final double precipitation;

  factory StopRain.fromJson(Map<String, dynamic> json) => StopRain(
        stopId: json['stopId'] as String,
        name: json['name'] as String,
        fromMinute: json['fromMinute'] as int,
        probability: json['probability'] as int,
        precipitation: (json['precipitation'] as num?)?.toDouble() ?? 0,
      );
}

/// Previsione di una giornata nel punto in cui inizia (prima tappa o partenza). °C, mm, km/h.
class DayWeather {
  const DayWeather({
    required this.dayId,
    required this.date,
    required this.place,
    required this.code,
    required this.temperatureMax,
    required this.temperatureMin,
    this.precipitationProbability,
    this.precipitation = 0,
    this.windMax = 0,
    this.rain,
  });

  final String dayId;
  final DateTime date;
  final String place;
  final int code;
  final double temperatureMax;
  final double temperatureMin;
  final int? precipitationProbability;
  final double precipitation;
  final double windMax;

  /// Tappe all'aperto sotto la pioggia nelle ore della visita; null se la previsione oraria non è disponibile.
  final List<StopRain>? rain;

  WeatherKind get kind => WeatherKind.fromCode(code);

  /// Pioggia probabile o abbondante: conviene ripensare le tappe all'aperto.
  bool get likelyRain => (precipitationProbability ?? 0) >= 60 || precipitation >= 5;

  /// "Pioggia 14°/6°, pioggia 80%" (il "·" di Overpass resta attaccato alla parola che segue).
  String get summary {
    final probability = precipitationProbability;
    final base = '${kind.label} ${temperatureMax.round()}°/${temperatureMin.round()}°';
    return probability != null && probability >= 20 ? '$base, ${l10n.weatherRainChance(probability)}' : base;
  }

  /// Pioggia sulla tappa nelle ore della visita, se è all'aperto.
  StopRain? rainFor(String stopId) => rain?.where((r) => r.stopId == stopId).firstOrNull;

  /// Tappe all'aperto sotto la pioggia: dalla previsione oraria (solo quelle ancora nella giornata) oppure, senza,
  /// tutte quelle all'aperto se la giornata è piovosa.
  List<TripStop> rainyStops(TripDay day) {
    final rain = this.rain;
    if (rain == null) return likelyRain ? day.stops.where((s) => s.outdoor).toList() : const [];
    return day.stops.where((s) => rain.any((r) => r.stopId == s.id)).toList();
  }

  /// Ora da cui piove sulle tappe all'aperto, se nota dalla previsione oraria.
  int? rainFromMinute(TripDay day) {
    final minutes = [for (final s in rainyStops(day)) ?rainFor(s.id)?.fromMinute];
    return minutes.isEmpty ? null : minutes.reduce((a, b) => a < b ? a : b);
  }

  factory DayWeather.fromJson(Map<String, dynamic> json) => DayWeather(
        dayId: json['dayId'] as String,
        date: DateTime.parse(json['date'] as String),
        place: json['place'] as String,
        code: json['code'] as int,
        temperatureMax: (json['temperatureMax'] as num).toDouble(),
        temperatureMin: (json['temperatureMin'] as num).toDouble(),
        precipitationProbability: json['precipitationProbability'] as int?,
        precipitation: (json['precipitation'] as num?)?.toDouble() ?? 0,
        windMax: (json['windMax'] as num?)?.toDouble() ?? 0,
        rain: json['rain'] == null ? null : [for (final r in json['rain'] as List<dynamic>) StopRain.fromJson(r as Map<String, dynamic>)],
      );
}

/// Previsioni del viaggio: solo le giornate nei prossimi 16 giorni. [source] va citata (CC BY 4.0).
class TripWeather {
  const TripWeather({required this.available, this.source = 'Open-Meteo.com', this.days = const []});

  final bool available;
  final String source;
  final List<DayWeather> days;

  DayWeather? forDay(String dayId) => days.where((d) => d.dayId == dayId).firstOrNull;

  factory TripWeather.fromJson(Map<String, dynamic> json) => TripWeather(
        available: json['available'] as bool? ?? false,
        source: json['source'] as String? ?? 'Open-Meteo.com',
        days: [for (final d in json['days'] as List<dynamic>? ?? const []) DayWeather.fromJson(d as Map<String, dynamic>)],
      );
}
