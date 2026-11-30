/// Testo letto su uno scontrino: le righe come le restituisce il riconoscimento del testo, con la loro posizione
/// nell'immagine (in pixel). Si può salvare in JSON: così le letture di scontrini veri diventano casi di test.
class ReceiptReading {
  const ReceiptReading(this.lines);

  final List<ReceiptLine> lines;

  factory ReceiptReading.fromJson(Map<String, dynamic> json) =>
      ReceiptReading([for (final l in json['lines'] as List) ReceiptLine.fromJson(l as Map<String, dynamic>)]);

  Map<String, dynamic> toJson() => {'lines': [for (final l in lines) l.toJson()]};
}

class ReceiptLine {
  const ReceiptLine(this.text, {required this.left, required this.top, required this.right, required this.bottom});

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;

  factory ReceiptLine.fromJson(Map<String, dynamic> json) {
    final box = [for (final v in json['box'] as List) (v as num).toDouble()];
    return ReceiptLine(json['text'] as String, left: box[0], top: box[1], right: box[2], bottom: box[3]);
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'box': [left.round(), top.round(), right.round(), bottom.round()],
      };
}
