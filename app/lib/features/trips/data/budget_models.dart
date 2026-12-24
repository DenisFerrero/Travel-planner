import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';

DateTime? _date(Object? value) {
  if (value == null) return null;
  final parts = (value as String).split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

/// Importo dell'API (decimale) in centesimi, per fare i conti senza errori di arrotondamento.
int toCents(Object? value) => ((value as num) * 100).round();

enum ExpenseCategory {
  lodging('Lodging', Icons.hotel_outlined, Color(0xFF2F7F8A)),
  transport('Transport', Icons.directions_transit_outlined, Color(0xFF5A6B91)),
  food('Food', Icons.restaurant_outlined, Color(0xFFC0792A)),
  tickets('Tickets', Icons.confirmation_number_outlined, Color(0xFF8C5E14)),
  shopping('Shopping', Icons.shopping_bag_outlined, Color(0xFF7A5C8E)),
  other('Other', Icons.more_horiz, Color(0xFF55696D)),

  /// Rimborso tra partecipanti: conta nei saldi, non nel totale speso. Non si sceglie nel modulo della spesa.
  settlement('Settlement', Icons.handshake_outlined, Color(0xFF2F7F8A));

  const ExpenseCategory(this.apiName, this.icon, this._color);

  final String apiName;

  String get label => switch (this) {
        lodging => l10n.expenseLodging,
        transport => l10n.expenseTransport,
        food => l10n.expenseFood,
        tickets => l10n.expenseTickets,
        shopping => l10n.expenseShopping,
        other => l10n.expenseOther,
        settlement => l10n.expenseSettlement,
      };

  bool get isSettlement => this == settlement;

  /// Categorie da scegliere per una spesa.
  static List<ExpenseCategory> get spending => [for (final c in values) if (!c.isSettlement) c];
  final IconData icon;
  final Color _color;

  /// Colore della categoria, schiarito nel tema scuro.
  Color get color => AppColors.adapt(_color);

  static ExpenseCategory fromApi(String? value) => values.firstWhere((c) => c.apiName == value, orElse: () => other);
}

/// Persona citata da una spesa o da un allegato; [isMember] = false se non partecipa più al viaggio, [deleted] se ha
/// eliminato l'account (il nome è allora "Account eliminato" nella lingua dell'app).
class PersonRef {
  const PersonRef({required this.userId, required this.displayName, this.isMember = true, this.deleted = false});

  final String userId;
  final String displayName;
  final bool isMember;
  final bool deleted;

  /// Ex partecipante con il suo nome: le righe aggiungono "(ex)" o "non partecipa più".
  bool get isFormer => !isMember && !deleted;

  /// Nome breve per le righe compatte: "Giulia" da "Giulia Bianchi".
  String get firstName => deleted ? displayName : displayName.trim().split(RegExp(r'\s+')).first;

  factory PersonRef.fromJson(Map<String, dynamic> json) {
    final deleted = json['deleted'] as bool? ?? false;
    return PersonRef(
      userId: json['userId'] as String,
      displayName: deleted ? l10n.accountDeletedName : json['displayName'] as String,
      isMember: json['isMember'] as bool? ?? true,
      deleted: deleted,
    );
  }
}

/// Come si divide una spesa: parti uguali, quote (es. 2 per una coppia) o importi per persona.
enum SplitMode {
  equal('Equal'),
  shares('Shares'),
  amounts('Amounts');

  const SplitMode(this.apiName);

  final String apiName;

  String get label => switch (this) {
        equal => l10n.splitModeEqual,
        shares => l10n.splitModeShares,
        amounts => l10n.splitModeAmounts,
      };

  static SplitMode fromApi(String? value) => values.firstWhere((m) => m.apiName == value, orElse: () => equal);
}

class Expense {
  const Expense({
    required this.id,
    required this.description,
    required this.category,
    required this.amountCents,
    required this.currency,
    required this.exchangeRate,
    required this.tripAmountCents,
    required this.paidBy,
    required this.splitBetween,
    this.splitMode = SplitMode.equal,
    this.splitWeights = const [],
    this.date,
    this.dayId,
    this.stopId,
    this.notes,
    this.createdAt,
    this.journeyLegId,
  });

  final String id;
  final String description;
  final ExpenseCategory category;

  /// Importo nella valuta della spesa, in centesimi.
  final int amountCents;
  final String currency;
  final double exchangeRate;

  /// Importo convertito nella valuta del viaggio, in centesimi.
  final int tripAmountCents;
  final PersonRef paidBy;
  final List<PersonRef> splitBetween;
  final SplitMode splitMode;

  /// Quote o importi (nella valuta della spesa) nello stesso ordine di [splitBetween]; vuoto con le parti uguali.
  final List<double> splitWeights;
  final DateTime? date;
  final String? dayId;
  final String? stopId;
  final String? notes;
  final DateTime? createdAt;

  /// Tratta di uno spostamento da cui è nata la spesa.
  final String? journeyLegId;

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'] as String,
        description: json['description'] as String,
        category: ExpenseCategory.fromApi(json['category'] as String?),
        amountCents: toCents(json['amount']),
        currency: json['currency'] as String,
        exchangeRate: (json['exchangeRate'] as num).toDouble(),
        tripAmountCents: toCents(json['amountInTripCurrency']),
        paidBy: PersonRef.fromJson(json['paidBy'] as Map<String, dynamic>),
        splitBetween: [for (final p in json['splitBetween'] as List) PersonRef.fromJson(p as Map<String, dynamic>)],
        splitMode: SplitMode.fromApi(json['splitMode'] as String?),
        splitWeights: [for (final w in (json['splitWeights'] as List?) ?? const []) (w as num).toDouble()],
        date: _date(json['date']),
        dayId: json['dayId'] as String?,
        stopId: json['stopId'] as String?,
        notes: json['notes'] as String?,
        createdAt: json['createdAt'] == null ? null : DateTime.parse(json['createdAt'] as String).toLocal(),
        journeyLegId: json['journeyLegId'] as String?,
      );
}

/// Nuova spesa o modifica, come la invia il client.
class ExpenseDraft {
  const ExpenseDraft({
    required this.description,
    required this.category,
    required this.amountCents,
    required this.currency,
    required this.paidByUserId,
    required this.splitBetween,
    this.splitMode = SplitMode.equal,
    this.splitWeights = const [],
    this.exchangeRate,
    this.date,
    this.dayId,
    this.stopId,
    this.notes,
    this.journeyLegId,
  });

  /// Giorno della spesa senza giornata: l'app non lo fa scegliere, ma non deve perderlo.
  final DateTime? date;
  final String description;
  final ExpenseCategory category;
  final int amountCents;
  final String currency;
  final double? exchangeRate;
  final String paidByUserId;
  final List<String> splitBetween;
  final SplitMode splitMode;

  /// Quote, o importi in euro (non centesimi) come il campo amount, nello stesso ordine di [splitBetween].
  final List<double> splitWeights;
  final String? dayId;
  final String? stopId;
  final String? notes;
  final String? journeyLegId;

  Map<String, dynamic> toJson() => {
        'description': description,
        'category': category.apiName,
        'amount': amountCents / 100,
        'currency': currency,
        'exchangeRate': ?exchangeRate,
        'paidByUserId': paidByUserId,
        'splitBetween': splitBetween,
        'splitMode': splitMode.apiName,
        'splitWeights': splitMode == SplitMode.equal ? const <double>[] : splitWeights,
        'date': ?(date == null ? null : Fmt.isoDate(date!)),
        'dayId': dayId,
        'stopId': stopId,
        'notes': notes,
        'journeyLegId': journeyLegId,
      };
}

enum AttachmentKind {
  pdf(Icons.picture_as_pdf_outlined, Color(0xFFB3261E)),
  image(Icons.image_outlined, Color(0xFF2F7F8A)),
  text(Icons.description_outlined, Color(0xFF55696D));

  const AttachmentKind(this.icon, this._color);

  final IconData icon;
  final Color _color;

  Color get color => AppColors.adapt(_color);
}

class Attachment {
  const Attachment({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.size,
    required this.uploadedBy,
    required this.createdAt,
    this.dayId,
    this.stopId,
    this.lodgingId,
    this.expenseId,
    this.journeyLegId,
  });

  final String id;
  final String fileName;
  final String contentType;
  final int size;
  final PersonRef uploadedBy;
  final DateTime createdAt;
  final String? dayId;
  final String? stopId;
  final String? lodgingId;
  final String? expenseId;

  /// Tratta di uno spostamento (biglietto, carta d'imbarco).
  final String? journeyLegId;

  AttachmentKind get kind => contentType == 'application/pdf'
      ? AttachmentKind.pdf
      : contentType.startsWith('image/')
          ? AttachmentKind.image
          : AttachmentKind.text;

  factory Attachment.fromJson(Map<String, dynamic> json) => Attachment(
        id: json['id'] as String,
        fileName: json['fileName'] as String,
        contentType: json['contentType'] as String,
        size: json['size'] as int,
        uploadedBy: PersonRef.fromJson(json['uploadedBy'] as Map<String, dynamic>),
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        dayId: json['dayId'] as String?,
        stopId: json['stopId'] as String?,
        lodgingId: json['lodgingId'] as String?,
        journeyLegId: json['journeyLegId'] as String?,
        expenseId: json['expenseId'] as String?,
      );
}

/// Collegamenti di un allegato (tutti facoltativi).
class AttachmentLinks {
  const AttachmentLinks({this.dayId, this.stopId, this.lodgingId, this.expenseId, this.journeyLegId});

  static const none = AttachmentLinks();

  final String? dayId;
  final String? stopId;
  final String? lodgingId;
  final String? expenseId;

  /// Biglietti e carte d'imbarco: la tratta di uno spostamento.
  final String? journeyLegId;

  Map<String, dynamic> toJson() => {'dayId': dayId, 'stopId': stopId, 'lodgingId': lodgingId, 'expenseId': expenseId, 'journeyLegId': journeyLegId};
}

/// Budget previsto per una categoria di spese.
class CategoryBudget {
  const CategoryBudget(this.category, this.cents);

  final ExpenseCategory category;
  final int cents;
}

/// Budget previsto del viaggio, nella valuta del viaggio: un totale e/o un importo per categoria.
/// Con [perPerson] gli importi sono a persona e per il gruppo si moltiplicano per i partecipanti.
class TripBudget {
  const TripBudget({this.totalCents, this.perPerson = false, this.categories = const []});

  final int? totalCents;
  final bool perPerson;
  final List<CategoryBudget> categories;

  bool get isEmpty => totalCents == null && categories.isEmpty;

  /// Importo indicato per una categoria, se c'è.
  int? categoryCents(ExpenseCategory category) => categories.where((c) => c.category == category).firstOrNull?.cents;

  /// Totale previsto per il gruppo: il totale indicato o, se manca, la somma delle categorie.
  int groupTotalCents(int people) => groupCents(totalCents ?? categories.fold(0, (a, c) => a + c.cents), people);

  /// Un importo del budget riportato al gruppo.
  int groupCents(int cents, int people) => perPerson ? cents * (people < 1 ? 1 : people) : cents;

  factory TripBudget.fromJson(Map<String, dynamic> json) => TripBudget(
        totalCents: json['total'] == null ? null : ((json['total'] as num) * 100).round(),
        perPerson: json['perPerson'] as bool? ?? false,
        categories: [
          for (final c in (json['categories'] as List?) ?? const [])
            CategoryBudget(ExpenseCategory.fromApi((c as Map)['category'] as String?), ((c['amount'] as num) * 100).round()),
        ],
      );

  Map<String, dynamic> toJson() => {
        'total': totalCents == null ? null : totalCents! / 100,
        'perPerson': perPerson,
        'categories': [for (final c in categories) {'category': c.category.apiName, 'amount': c.cents / 100}],
      };
}
