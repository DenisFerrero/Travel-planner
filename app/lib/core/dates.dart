/// Date di calendario (giorni senza ora). Le date dell'app sono mezzanotti locali: tra due mezzanotti non passano
/// sempre 24 ore (23 a fine marzo, 25 a fine ottobre), quindi i giorni non si contano con `difference().inDays` né
/// si aggiungono con `Duration(days: n)`, ma sulle date.
library;

/// Giorni di calendario da [from] a [to] (negativi se [to] viene prima). Conta solo anno, mese e giorno.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Mezzanotte (locale) del giorno [days] giorni di calendario dopo [date] (prima se negativo).
DateTime addDays(DateTime date, int days) => DateTime(date.year, date.month, date.day + days);

/// Data "aaaa-mm-gg" dell'API come mezzanotte locale.
DateTime parseDate(String value) {
  final parts = value.split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

/// Mezzanotte locale come data "aaaa-mm-gg" dell'API.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
