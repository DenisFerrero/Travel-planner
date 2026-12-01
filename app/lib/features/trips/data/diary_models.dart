import 'budget_models.dart';

/// "Ci siamo stati" su una tappa: spunta del gruppo. [userId] è chi l'ha segnata (null se segnata offline o se non
/// partecipa più).
class StopVisit {
  const StopVisit({required this.at, this.userId});

  final DateTime at;
  final String? userId;

  factory StopVisit.fromJson(Map<String, dynamic> json) =>
      StopVisit(at: DateTime.parse(json['at'] as String).toLocal(), userId: json['userId'] as String?);
}

/// Voto personale di un partecipante a una tappa (da 1 a 5) con la frase facoltativa.
class StopReview {
  const StopReview({required this.stopId, required this.user, required this.rating, this.comment, required this.updatedAt});

  static const maxCommentLength = 280;

  final String stopId;
  final PersonRef user;
  final int rating;
  final String? comment;
  final DateTime updatedAt;

  factory StopReview.fromJson(Map<String, dynamic> json) => StopReview(
        stopId: json['stopId'] as String,
        user: PersonRef.fromJson(json['user'] as Map<String, dynamic>),
        rating: json['rating'] as int,
        comment: json['comment'] as String?,
        updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
      );
}

/// Media dei voti di una tappa (o di un luogo).
class RatingSummary {
  const RatingSummary(this.average, this.count);

  final double average;
  final int count;

  static RatingSummary? of(Iterable<int> ratings) {
    final list = ratings.toList();
    return list.isEmpty ? null : RatingSummary(list.reduce((a, b) => a + b) / list.length, list.length);
  }
}

/// Voce del diario di una giornata, visibile a tutti; la cambia solo chi l'ha scritta.
class DiaryEntry {
  const DiaryEntry({required this.id, required this.dayId, required this.author, required this.text, required this.createdAt, required this.updatedAt});

  static const maxTextLength = 2000;

  final String id;
  final String dayId;
  final PersonRef author;
  final String text;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory DiaryEntry.fromJson(Map<String, dynamic> json) => DiaryEntry(
        id: json['id'] as String,
        dayId: json['dayId'] as String,
        author: PersonRef.fromJson(json['author'] as Map<String, dynamic>),
        text: json['text'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
      );
}
