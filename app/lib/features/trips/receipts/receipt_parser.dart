import '../data/budget_models.dart';
import 'receipt_reading.dart';

/// Quanto è affidabile un campo ricavato dallo scontrino. [low] = indovinato: l'app lo evidenzia da controllare.
enum Confidence { low, medium, high }

/// Campi della spesa ricavati da uno scontrino; ognuno può mancare.
class ReceiptDraft {
  const ReceiptDraft({
    this.merchant,
    this.merchantConfidence = Confidence.low,
    this.totalCents,
    this.totalConfidence = Confidence.low,
    this.currency,
    this.date,
    this.category,
  });

  final String? merchant;
  final Confidence merchantConfidence;
  final int? totalCents;
  final Confidence totalConfidence;

  /// Codice ISO (es. "EUR") se sullo scontrino c'è un simbolo o un codice riconoscibile.
  final String? currency;
  final DateTime? date;
  final ExpenseCategory? category;

  bool get isEmpty => merchant == null && totalCents == null && date == null;
}

/// Interpreta il testo di uno scontrino. Le regole seguono il "documento commerciale" dei registratori telematici
/// italiani (TOTALE COMPLESSIVO, DI CUI IVA, PAGAMENTO CONTANTE/ELETTRONICO, RESTO), con le voci più comuni di
/// altri paesi per gli scontrini esteri.
ReceiptDraft parseReceipt(ReceiptReading reading) {
  final rows = _rows(reading.lines);
  if (rows.isEmpty) return const ReceiptDraft();
  final (total, totalConfidence) = _total(rows);
  final (merchant, merchantConfidence) = _merchant(rows);
  return ReceiptDraft(
    merchant: merchant,
    merchantConfidence: merchantConfidence,
    totalCents: total,
    totalConfidence: totalConfidence,
    currency: _currency(rows, total),
    date: _date(rows),
    category: _category(rows, merchant),
  );
}

/// Riga dello scontrino ricomposta: descrizione e importo stanno spesso in blocchi separati alla stessa altezza.
class _Row {
  _Row(this.lines);

  final List<ReceiptLine> lines;

  late final String text = lines.map((l) => l.text.trim()).join(' ');

  /// Testo in maiuscolo senza accenti, per confrontarlo con le parole chiave.
  late final String key = _normalize(text);
  late final double height = lines.map((l) => l.height).reduce((a, b) => a > b ? a : b);
  late final double top = lines.map((l) => l.top).reduce((a, b) => a < b ? a : b);

  /// Importi della riga da sinistra a destra, in centesimi.
  late final List<int> amounts = _amounts(text);
}

List<_Row> _rows(List<ReceiptLine> lines) {
  final sorted = [...lines.where((l) => l.text.trim().isNotEmpty)]..sort((a, b) => a.centerY.compareTo(b.centerY));
  if (sorted.isEmpty) return [];
  final heights = [for (final l in sorted) l.height]..sort();
  final tolerance = heights[heights.length ~/ 2] * 0.6;

  final rows = <List<ReceiptLine>>[];
  for (final line in sorted) {
    final row = rows.lastOrNull;
    if (row != null && (line.centerY - row.map((l) => l.centerY).reduce((a, b) => a + b) / row.length).abs() <= tolerance) {
      row.add(line);
    } else {
      rows.add([line]);
    }
  }
  return [for (final r in rows) _Row(r..sort((a, b) => a.left.compareTo(b.left)))];
}

String _normalize(String text) {
  const accents = {'À': 'A', 'Á': 'A', 'È': 'E', 'É': 'E', 'Ì': 'I', 'Í': 'I', 'Ò': 'O', 'Ó': 'O', 'Ù': 'U', 'Ú': 'U', 'Ä': 'A', 'Ö': 'O', 'Ü': 'U'};
  final upper = text.toUpperCase();
  return [for (final c in upper.split('')) accents[c] ?? c].join().replaceAll(RegExp(r'\s+'), ' ');
}

// Importo con due decimali, con la virgola o il punto, anche con separatore delle migliaia: 1.234,50 / 1,234.50 / 23,50.
final _amountPattern = RegExp(r"(?<![\d.,])-?\d{1,3}(?:[.,' ]\d{3})*[.,]\d{2}(?![\d])|(?<![\d.,])-?\d+[.,]\d{2}(?![\d])");

List<int> _amounts(String text) {
  // Errori tipici del riconoscimento tra le cifre: "23,5O" → "23,50".
  final cleaned = text.replaceAllMapped(RegExp(r'(?<=\d[.,]?\d?)[Oo](?=\d|\b)'), (_) => '0');
  final result = <int>[];
  for (final m in _amountPattern.allMatches(cleaned)) {
    final raw = m[0]!;
    if (raw.startsWith('-')) continue; // sconti e storni
    final digits = raw.replaceAll(RegExp(r"[^\d]"), '');
    result.add(int.parse(digits));
  }
  return result;
}

/// Voci del totale, dalla più affidabile. Il punteggio decide quale vince se ce ne sono più d'una.
const _totalKeys = <String, int>{
  'TOTALE COMPLESSIVO': 100,
  'IMPORTO PAGATO': 90,
  'GRAND TOTAL': 90,
  'TOTAL TTC': 90,
  'TOTALE EURO': 85,
  'TOTALE EUR': 85,
  'TOTALE DA PAGARE': 85,
  'TOTALE': 80,
  'AMOUNT DUE': 80,
  'BALANCE DUE': 80,
  'TOTAL A PAGAR': 80,
  'TOTAL': 75,
  'SUMME': 75,
  'GESAMTBETRAG': 75,
  'GESAMT': 70,
  'TOTAAL': 70,
  'IMPORTE': 65,
  'MONTANT': 60,
  'TOT': 55,
};

/// Righe che contengono importi ma non sono il totale.
final _notTotal = RegExp(
  r'SUB ?TOTAL|DI CUI|\bIVA\b|IMPONIBILE|RESTO|CONTANT|SCONTO|\bCASH\b|CHANGE|\bTIP\b|MANCIA|\bNETTO\b|\bTAX\b|MWST|\bVAT\b|\bTVA\b|\bHT\b|^BAR\b|RENDU|CAMBIO|RUECKGELD|RUCKGELD|GEGEBEN|ESPECES|EFECTIVO|BUONO|ARTICOLI|PEZZI',
);

final _electronicPayment = RegExp(r'PAGAMENTO ELETTRONICO|ELETTRONICO|CARTA|BANCOMAT|POS\b|CARD|VISA|MASTERCARD|KARTE|CARTE');

(int?, Confidence) _total(List<_Row> rows) {
  _Row? best;
  var bestScore = 0;
  int? bestAmount;
  for (final (i, row) in rows.indexed) {
    if (_notTotal.hasMatch(row.key)) continue;
    for (final MapEntry(:key, :value) in _totalKeys.entries) {
      if (value <= bestScore || !RegExp('(^|[^A-Z])${RegExp.escape(key)}([^A-Z]|\$)').hasMatch(row.key)) continue;
      // L'importo sta a destra sulla stessa riga o, negli scontrini stretti, sotto.
      final amount = row.amounts.lastOrNull ?? (i + 1 < rows.length && !_notTotal.hasMatch(rows[i + 1].key) ? rows[i + 1].amounts.lastOrNull : null);
      if (amount == null || amount == 0) continue;
      best = row;
      bestScore = value;
      bestAmount = amount;
    }
  }

  final candidates = [for (final r in rows) if (!_notTotal.hasMatch(r.key)) ...r.amounts];
  if (best == null || bestAmount == null) {
    // Senza la voce del totale: l'importo più grande, meglio se compare più volte (totale e pagamento).
    if (candidates.isEmpty) return (null, Confidence.low);
    final max = candidates.reduce((a, b) => a > b ? a : b);
    return (max, Confidence.low);
  }

  // Controlli di coerenza: pagamento con carta uguale al totale, contanti meno resto, nessun importo più grande.
  final paidByCard = [
    for (final r in rows)
      if (r != best && _electronicPayment.hasMatch(r.key) && !RegExp(r'RESTO|CHANGE').hasMatch(r.key)) ...r.amounts,
  ];
  final cash = rows.where((r) => RegExp(r'CONTANT|\bCASH\b|^BAR\b|GEGEBEN|ESPECES|EFECTIVO').hasMatch(r.key)).expand((r) => r.amounts).firstOrNull;
  final change = rows.where((r) => RegExp(r'RESTO|CHANGE|RUECKGELD|RUCKGELD|RENDU|CAMBIO').hasMatch(r.key)).expand((r) => r.amounts).firstOrNull;
  final confirmed = paidByCard.contains(bestAmount) || (cash != null && change != null && cash - change == bestAmount);
  final largest = candidates.every((a) => a <= bestAmount!);
  return (bestAmount, confirmed || (bestScore >= 80 && largest) ? Confidence.high : Confidence.medium);
}

/// Righe dell'intestazione che non sono il nome dell'esercizio.
final _notMerchant = RegExp(
  r'DOCUMENTO|COMMERCIALE|SCONTRINO|FISCALE|P\.? ?IVA|PARTITA|\bC\.? ?F\.?\b|COD\.? ?FISC|\bVIA\b|\bV\.LE\b|VIALE|PIAZZA|\bP\.ZA\b|CORSO|\bC\.SO\b|LARGO|STRADA|STRASSE|\bRUE\b|CALLE|AVENUE|\bTEL\b|TELEFONO|\bFAX\b|WWW|HTTP|@|\b\d{5}\b|CASSA|OPERATORE|BENVENUTI|WELCOME|GRAZIE|THANK|VENDITA|PRESTAZIONE|RT ?\d|MATRICOLA|\bN\.? ?\d|ORARI|APERTO',
);

final _legalForm = RegExp(r'\b(S\.?R\.?L\.?S?|S\.?N\.?C\.?|S\.?A\.?S\.?|S\.?P\.?A\.?|SOC\.? ?COOP\.?|GMBH|S\.?A\.?R\.?L\.?|LTD\.?|INC\.?|SAS|SARL|SL|S\.?L\.?U?)\b\.?', caseSensitive: false);

(String?, Confidence) _merchant(List<_Row> rows) {
  // Il nome sta nelle prime righe; si sceglie quella scritta più grande.
  final header = rows.take(8).where((r) {
    final letters = r.text.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
    return letters.length >= 3 && !_notMerchant.hasMatch(r.key) && r.amounts.isEmpty && _dateIn(r.text) == null;
  }).toList();
  if (header.isEmpty) return (null, Confidence.low);

  final tallest = header.reduce((a, b) => b.height > a.height * 1.15 ? b : a);
  final legal = _legalForm.hasMatch(tallest.text);
  var name = tallest.text.replaceAll(_legalForm, '').replaceAll(RegExp(r'[\s,.\-*]+$'), '').replaceAll(RegExp(r'^[\s*\-]+'), '').trim();
  if (name.length < 3) return (null, Confidence.low);
  if (name == name.toUpperCase()) name = _titleCase(name);
  final distinct = header.length == 1 || tallest.height > header.where((r) => r != tallest).map((r) => r.height).reduce((a, b) => a > b ? a : b) * 1.15;
  // Una ragione sociale ("ROSSI S.R.L.") spesso non è l'insegna che l'utente riconosce.
  return (name, distinct && !legal ? Confidence.medium : Confidence.low);
}

String _titleCase(String text) => text.toLowerCase().split(' ').map((w) {
      if (w.isEmpty) return w;
      const lower = {'da', 'di', 'del', 'della', 'dei', 'e', 'al', 'alla', 'il', 'la', 'lo', 'le', 'de', 'du', 'the', 'and', 'of'};
      return lower.contains(w) ? w : w[0].toUpperCase() + w.substring(1);
    }).join(' ').replaceFirstMapped(RegExp(r'^\w'), (m) => m[0]!.toUpperCase());

DateTime? _dateIn(String text) {
  final iso = RegExp(r'\b(20\d{2})-(\d{1,2})-(\d{1,2})\b').firstMatch(text);
  if (iso != null) return _validDate(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  final m = RegExp(r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2})\b').firstMatch(text);
  if (m == null) return null;
  var (a, b, year) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  if (year < 100) year += 2000;
  // Giorno prima del mese, come in Europa; il contrario solo se il secondo numero non può essere un mese.
  return b > 12 ? _validDate(year, a, b) : _validDate(year, b, a);
}

DateTime? _validDate(int year, int month, int day) {
  if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.month == month ? date : null;
}

DateTime? _date(List<_Row> rows) {
  // Prima la riga del documento ("DOCUMENTO N. 0042-0013 del 10-04-2027"), poi qualsiasi data.
  for (final preferred in [true, false]) {
    for (final row in rows) {
      if (preferred && !RegExp(r'DOCUMENTO|\bDATA\b|\bDATE\b|DATUM|FECHA').hasMatch(row.key)) continue;
      if (_dateIn(row.text) case final date?) return date;
    }
  }
  return null;
}

const _currencySigns = <String, String>{
  '€': 'EUR', 'EUR': 'EUR', 'EURO': 'EUR',
  'CHF': 'CHF', 'FR.': 'CHF',
  '£': 'GBP', 'GBP': 'GBP',
  'US\$': 'USD', 'USD': 'USD',
  'KČ': 'CZK', 'CZK': 'CZK',
  'ZŁ': 'PLN', 'PLN': 'PLN',
  'FT': 'HUF', 'HUF': 'HUF',
  '¥': 'JPY', 'JPY': 'JPY',
  '₺': 'TRY', 'TRY': 'TRY',
  'SEK': 'SEK', 'NOK': 'NOK', 'DKK': 'DKK', 'CAD': 'CAD', 'AUD': 'AUD',
};

String? _currency(List<_Row> rows, int? total) {
  String? find(String text) {
    final upper = text.toUpperCase();
    for (final MapEntry(:key, :value) in _currencySigns.entries) {
      final word = RegExp(r'^[A-ZČŁ.]+$').hasMatch(key);
      if (word ? RegExp('(^|[^A-Z])${RegExp.escape(key)}([^A-Z]|\$)').hasMatch(upper) : upper.contains(key)) return value;
    }
    return null;
  }

  // Prima la riga del totale, poi la valuta più citata nel resto dello scontrino.
  final totalRow = rows.where((r) => total != null && r.amounts.contains(total) && !_notTotal.hasMatch(r.key)).firstOrNull;
  if (totalRow != null) {
    if (find(totalRow.text) case final c?) return c;
  }
  final counts = <String, int>{};
  for (final r in rows) {
    if (find(r.text) case final c?) counts[c] = (counts[c] ?? 0) + 1;
  }
  // Il documento commerciale (e la partita IVA) esistono solo sugli scontrini italiani: euro anche senza simbolo.
  if (counts.isEmpty) return rows.any((r) => RegExp(r'DOCUMENTO COMMERCIALE|P\.? ?IVA').hasMatch(r.key)) ? 'EUR' : null;
  return (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
}

/// Parole che fanno capire il tipo di esercizio, cercate nel nome e nell'intestazione.
const _categoryWords = <ExpenseCategory, List<String>>{
  ExpenseCategory.lodging: ['HOTEL', 'ALBERGO', 'B&B', 'BED AND BREAKFAST', 'OSTELLO', 'HOSTEL', 'AGRITURISMO', 'CAMPING', 'RESIDENCE', 'AFFITTACAMERE', 'TASSA DI SOGGIORNO'],
  ExpenseCategory.transport: [
    'CARBURANTE', 'BENZINA', 'GASOLIO', 'DIESEL', 'SELF SERVICE', 'AUTOSTRAD', 'PEDAGGIO', 'TAXI', 'TRENITALIA', 'ITALO',
    'PARCHEGGIO', 'PARKING', 'NOLEGGIO', 'TRAGHETT', 'FERRY', 'METRO', 'BUS ', 'TRASPORTI',
  ],
  ExpenseCategory.tickets: ['MUSEO', 'MUSEI', 'MUSEUM', 'BIGLIETT', 'INGRESSO', 'TICKET', 'MOSTRA', 'TEATRO', 'CINEMA', 'GALLERIA', 'PARCO', 'VISITA', 'ESCURSION', 'TOUR'],
  ExpenseCategory.food: [
    'RISTORANTE', 'TRATTORIA', 'OSTERIA', 'PIZZERIA', 'PIZZA', 'BAR ', 'CAFFE', 'GELATERIA', 'GELATO', 'PASTICCERIA', 'PANIFICIO',
    'FORNO', 'ENOTECA', 'BIRRERIA', 'PUB', 'RESTAURANT', 'CAFE', 'BISTRO', 'TAVERNA', 'COPERTO', 'SUPERMERCATO', 'ALIMENTARI',
    'MARKET', 'CONAD', 'COOP', 'ESSELUNGA', 'CARREFOUR', 'LIDL', 'EUROSPIN', 'DESPAR', 'PAM ', 'AUTOGRILL', 'SUSHI', 'KEBAB',
  ],
  ExpenseCategory.shopping: ['ABBIGLIAMENTO', 'LIBRERIA', 'SOUVENIR', 'CALZATURE', 'PROFUMERIA', 'TABACCHI', 'EDICOLA', 'OTTICA'],
};

ExpenseCategory? _category(List<_Row> rows, String? merchant) {
  final header = '${_normalize(merchant ?? '')} ${rows.take(10).map((r) => r.key).join(' ')} ';
  final all = '${rows.map((r) => r.key).join(' ')} ';
  for (final text in [header, all]) {
    for (final MapEntry(:key, :value) in _categoryWords.entries) {
      if (value.any(text.contains)) return key;
    }
  }
  return null;
}
