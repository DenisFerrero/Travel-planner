import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../places/data/place_models.dart';
import 'budget_models.dart';

/// Opzione di una proposta: un luogo se ha le coordinate.
class ProposalOption {
  const ProposalOption({
    required this.id,
    required this.text,
    required this.createdBy,
    this.latitude,
    this.longitude,
    this.address,
    this.category,
    this.note,
    this.votes = const [],
  });

  final String id;
  final String text;
  final double? latitude;
  final double? longitude;
  final String? address;
  final PlaceCategory? category;
  final String? note;
  final PersonRef createdBy;

  /// Chi ha votato questa opzione, anche se poi è uscito dal viaggio.
  final List<PersonRef> votes;

  /// Voti che contano: quelli di chi partecipa ancora.
  Iterable<PersonRef> get validVotes => votes.where((p) => p.isMember);

  bool get isPlace => latitude != null && longitude != null;

  bool votedBy(String? userId) => votes.any((p) => p.userId == userId);

  factory ProposalOption.fromJson(Map<String, dynamic> json) => ProposalOption(
        id: json['id'] as String,
        text: json['text'] as String,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        address: json['address'] as String?,
        category: json['category'] == null ? null : PlaceCategory.fromApi(json['category'] as String?),
        note: json['note'] as String?,
        createdBy: PersonRef.fromJson(json['createdBy'] as Map<String, dynamic>),
        votes: [for (final p in json['votes'] as List? ?? const []) PersonRef.fromJson(p as Map<String, dynamic>)],
      );
}

/// Proposta al gruppo da votare. Chiusa, ha l'opzione scelta ([winner]); da un luogo scelto può nascere una tappa ([stopId]).
class Proposal {
  const Proposal({
    required this.id,
    required this.question,
    required this.createdBy,
    required this.createdAt,
    required this.options,
    this.dayId,
    this.deadline,
    this.multipleChoice = false,
    this.closedAt,
    this.closedBy,
    this.winner,
    this.stopId,
  });

  final String id;
  final String question;
  final String? dayId;

  /// Ultimo giorno per votare.
  final DateTime? deadline;
  final bool multipleChoice;
  final PersonRef createdBy;
  final DateTime createdAt;
  final DateTime? closedAt;
  final PersonRef? closedBy;
  final String? winner;
  final String? stopId;
  final List<ProposalOption> options;

  bool get isOpen => closedAt == null;

  /// Aperta oltre l'ultimo giorno per votare: si chiude comunque a mano.
  bool expiredOn(DateTime today) => isOpen && deadline != null && deadline!.isBefore(DateUtils.dateOnly(today));

  ProposalOption? get winnerOption => options.where((o) => o.id == winner).firstOrNull;

  /// Opzioni votate da [userId].
  List<String> votesOf(String? userId) => [for (final o in options) if (o.votedBy(userId)) o.id];

  /// Persone che hanno votato almeno un'opzione.
  int get voters => {for (final o in options) for (final p in o.validVotes) p.userId}.length;

  /// Voti dell'opzione che ne ha di più.
  int get mostVotes => options.fold(0, (m, o) => o.validVotes.length > m ? o.validVotes.length : m);

  /// Opzioni con più voti (più d'una a parità; vuoto se nessuno ha votato).
  List<ProposalOption> get leading {
    final most = mostVotes;
    return most == 0 ? const [] : [for (final o in options) if (o.validVotes.length == most) o];
  }

  factory Proposal.fromJson(Map<String, dynamic> json) => Proposal(
        id: json['id'] as String,
        question: json['question'] as String,
        dayId: json['dayId'] as String?,
        deadline: json['deadline'] == null ? null : DateTime.parse(json['deadline'] as String),
        multipleChoice: json['multipleChoice'] as bool? ?? false,
        createdBy: PersonRef.fromJson(json['createdBy'] as Map<String, dynamic>),
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        closedAt: json['closedAt'] == null ? null : DateTime.parse(json['closedAt'] as String).toLocal(),
        closedBy: json['closedBy'] == null ? null : PersonRef.fromJson(json['closedBy'] as Map<String, dynamic>),
        winner: json['winner'] as String?,
        stopId: json['stopId'] as String?,
        options: [for (final o in json['options'] as List? ?? const []) ProposalOption.fromJson(o as Map<String, dynamic>)],
      );
}

/// Opzione nuova: testo libero oppure un luogo (nome, coordinate e indirizzo copiati).
class ProposalOptionDraft {
  const ProposalOptionDraft({required this.id, required this.text, this.author, this.latitude, this.longitude, this.address, this.category, this.note});

  /// Opzione con i dati di un luogo.
  factory ProposalOptionDraft.place(String id, Place place, {String? author}) => ProposalOptionDraft(
        id: id,
        author: author,
        text: place.name,
        latitude: place.latitude,
        longitude: place.longitude,
        address: place.address,
        category: place.category,
      );

  /// Generato dall'app: se la richiesta parte di nuovo (es. dalla coda offline) l'opzione non si duplica.
  final String id;
  final String text;

  /// Utente collegato: il server usa comunque chi fa la richiesta, l'app lo usa per le modifiche offline.
  final String? author;
  final double? latitude;
  final double? longitude;
  final String? address;
  final PlaceCategory? category;
  final String? note;

  bool get isPlace => latitude != null && longitude != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdByUserId': ?author,
        'text': text.trim(),
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
        'category': category?.apiName,
        'note': note?.trim().isEmpty ?? true ? null : note!.trim(),
      };
}

/// Proposta nuova (con [options]) o modificata (le opzioni si cambiano a parte).
class ProposalDraft {
  const ProposalDraft({required this.question, this.author, this.dayId, this.deadline, this.multipleChoice = false, this.options = const []});

  final String question;

  /// Utente collegato: il server usa comunque chi fa la richiesta, l'app lo usa per le modifiche offline.
  final String? author;
  final String? dayId;
  final DateTime? deadline;
  final bool multipleChoice;
  final List<ProposalOptionDraft> options;

  Map<String, dynamic> toJson() => {
        'question': question.trim(),
        'createdByUserId': ?author,
        'dayId': dayId,
        'deadline': deadline == null ? null : Fmt.isoDate(deadline!),
        'multipleChoice': multipleChoice,
        if (options.isNotEmpty) 'options': [for (final o in options) o.toJson()],
      };
}
