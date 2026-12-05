/// Date di calendario (giorni senza ora). Le date dell'app sono mezzanotti locali: tra due mezzanotti non passano
/// sempre 24 ore (23 a fine marzo, 25 a fine ottobre), quindi i giorni non si contano con `difference().inDays` né
/// si aggiungono con `Duration(days: n)`, ma sulle date.
library;

/// Giorni di calendario da [from] a [to] (negativi se [to] viene prima). Conta solo anno, mese e giorno.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Mezzanotte (locale) del giorno [days] giorni di calendario dopo [date] (prima se negativo).
DateTime addDays(DateTime date, int days) => DateTime(date.year, date.month, date.day + days);
