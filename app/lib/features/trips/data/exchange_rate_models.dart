/// Cambio suggerito dal server (cambi di riferimento BCE): 1 [from] = [rate] [to], cambio del giorno [date].
/// [offline]: senza rete, è l'ultimo cambio noto per la coppia di valute.
class ExchangeRateSuggestion {
  const ExchangeRateSuggestion({required this.from, required this.to, required this.rate, required this.date, this.offline = false});

  final String from;
  final String to;
  final double rate;
  final DateTime date;
  final bool offline;

  /// Null se il server non ha un suggerimento (servizio spento, BCE non raggiungibile, valuta non pubblicata).
  static ExchangeRateSuggestion? fromJson(Map<String, dynamic> json) => json['available'] != true || json['rate'] == null
      ? null
      : ExchangeRateSuggestion(
          from: json['from'] as String,
          to: json['to'] as String,
          rate: (json['rate'] as num).toDouble(),
          date: DateTime.parse(json['date'] as String),
        );

  Map<String, dynamic> toJson() => {'available': true, 'from': from, 'to': to, 'rate': rate, 'date': date.toIso8601String().substring(0, 10)};
}
