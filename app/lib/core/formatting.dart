import 'dates.dart';
import 'l10n.dart';

/// Formattazione di date, orari, durate e importi nella lingua dell'app (italiano, inglese o spagnolo).
abstract final class Fmt {
  static const _names = {
    'it': (
      weekdays: ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'],
      weekdaysLong: ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'],
      months: ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'],
      monthsLong: [
        'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
        'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
      ],
    ),
    'en': (
      weekdays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      weekdaysLong: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'],
      months: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
      monthsLong: [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December',
      ],
    ),
    'es': (
      weekdays: ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'],
      weekdaysLong: ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'],
      months: ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic'],
      monthsLong: [
        'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
        'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
      ],
    ),
  };

  /// Italiano e spagnolo scrivono i numeri allo stesso modo ("1.234,50 €"); l'inglese no.
  static bool get _commaDecimal => currentLanguage != 'en';
  static List<String> get _weekdays => _names[currentLanguage]!.weekdays;
  static List<String> get _weekdaysLong => _names[currentLanguage]!.weekdaysLong;
  static List<String> get _months => _names[currentLanguage]!.months;
  static List<String> get _monthsLong => _names[currentLanguage]!.monthsLong;

  /// Separatori decimale e migliaia: "1.234,5" in italiano e spagnolo, "1,234.5" in inglese.
  static String get _decimal => _commaDecimal ? ',' : '.';
  static String get _thousands => _commaDecimal ? '.' : ',';

  /// "apr" / "Apr"
  static String monthShort(int month) => _months[month - 1];

  /// "sab" / "Sat"
  static String weekdayShort(DateTime d) => _weekdays[d.weekday - 1];

  /// "sab 10 apr" / "Sat 10 Apr"
  static String shortDate(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

  /// "sabato 10 aprile" / "Saturday 10 April"
  static String longDate(DateTime d) => '${_weekdaysLong[d.weekday - 1]} ${d.day} ${_monthsLong[d.month - 1]}';

  /// "10–12 aprile 2027", "28 aprile – 3 maggio 2027", "30 dic 2026 – 2 gen 2027"
  static String dateRange(DateTime start, DateTime end) {
    if (start.year != end.year) {
      return '${start.day} ${_months[start.month - 1]} ${start.year} – ${end.day} ${_months[end.month - 1]} ${end.year}';
    }
    if (start.month != end.month) {
      return '${start.day} ${_monthsLong[start.month - 1]} – ${end.day} ${_monthsLong[end.month - 1]} ${end.year}';
    }
    if (start.day == end.day) return '${start.day} ${_monthsLong[start.month - 1]} ${start.year}';
    return '${start.day}–${end.day} ${_monthsLong[start.month - 1]} ${start.year}';
  }

  /// Minuti dalla mezzanotte in "HH:mm"; oltre le 24 si riparte da 00 (giorno dopo).
  static String clock(int minuteOfDay) {
    final m = minuteOfDay % 1440;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// "45 min", "1 h", "2 h 30"
  static String duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
  }

  /// "350 m", "1,2 km" / "1.2 km", "12 km"
  static String distance(int meters) {
    if (meters < 1000) return '${(meters / 10).round() * 10} m';
    final km = meters / 1000;
    return km < 10 ? '${km.toStringAsFixed(1).replaceAll('.', _decimal)} km' : '${km.round()} km';
  }

  static const _currencySymbols = {'EUR': '€', 'GBP': '£', 'USD': r'$', 'JPY': '¥', 'CHF': 'CHF'};

  /// Importo in centesimi: "1.234,50 €" in italiano e spagnolo, "€1,234.50" in inglese; "120,00 SEK" / "SEK 120.00".
  static String money(int cents, String currency) {
    final negative = cents < 0;
    final abs = cents.abs();
    final units = (abs ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => _thousands);
    final number = '$units$_decimal${(abs % 100).toString().padLeft(2, '0')}';
    final symbol = _currencySymbols[currency] ?? currency;
    final sign = negative ? '−' : '';
    if (_commaDecimal) return '$sign$number $symbol';
    return symbol.length == 1 ? '$sign$symbol$number' : '$sign$symbol $number';
  }

  /// Media dei voti con un decimale: "4,5" / "4.5".
  static String rating(double average) => average.toStringAsFixed(1).replaceAll('.', _decimal);

  /// "apr 2027" / "Apr 2027"
  static String monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';

  /// "820 KB", "1,4 MB" / "1.4 MB", "18,9 GB"
  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', _decimal)} MB';
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1).replaceAll('.', _decimal)} GB';
  }

  /// "adesso", "12 min fa", "3 h fa", "ieri, 18:40", "sab 28 nov, 18:40".
  static String ago(DateTime at, DateTime now) {
    final minutes = now.difference(at).inMinutes;
    final time = clock(at.hour * 60 + at.minute);
    if (minutes < 1) return l10n.notifJustNow;
    if (minutes < 60) return l10n.notifMinutesAgo(minutes);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    if (day == today) return l10n.notifHoursAgo(minutes ~/ 60);
    if (daysBetween(day, today) == 1) return l10n.notifYesterday(time);
    return '${shortDate(at)}, $time';
  }

  /// "yyyy-MM-dd" per l'API.
  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
