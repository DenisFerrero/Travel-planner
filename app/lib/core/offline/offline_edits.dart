import 'dart:convert';

import '../dates.dart';
import '../l10n.dart';
import '../formatting.dart';

/// Modifica che si può fare anche senza connessione: cambia il viaggio salvato sul dispositivo e va in coda.
class OfflineEdit {
  const OfflineEdit(this.trip, this.label);

  /// Viaggio (JSON come lo restituisce il server) con la modifica già applicata.
  final Map<String, dynamic> trip;
  final String label;
}

/// Copia modificabile di un JSON letto dall'archivio (che restituisce strutture immutabili).
Map<String, dynamic> mutableJson(Object? json) => jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

/// Ora della modifica che si sta applicando ([applyOffline] è sincrona: ne vale una alla volta).
var _now = '';

final _stopPath = RegExp(r'^/api/trips/([^/]+)/stops/([^/]+)$');
final _dayPath = RegExp(r'^/api/trips/([^/]+)/days/([^/]+)$');
final _delayPath = RegExp(r'^/api/trips/([^/]+)/days/([^/]+)/delay$');
final _expensesPath = RegExp(r'^/api/trips/([^/]+)/expenses(?:/([^/]+))?$');
final _budgetPath = RegExp(r'^/api/trips/([^/]+)/budget$');
final _debtRemindersPath = RegExp(r'^/api/trips/([^/]+)/debt-reminders$');
final _checklistPath = RegExp(r'^/api/trips/([^/]+)/checklist(?:/([^/]+)(?:/done/([^/]+))?)?$');
final _proposalsPath = RegExp(r'^/api/trips/([^/]+)/proposals(?:/([^/]+)(?:/(options|votes|close|stop)(?:/([^/]+))?)?)?$');
final _journeyPath = RegExp(r'^/api/trips/([^/]+)/journeys/([^/]+)$');
final _journeyLegPath = RegExp(r'^/api/trips/([^/]+)/journeys/([^/]+)/legs/([^/]+)$');
final _progressPath = RegExp(r'^/api/trips/([^/]+)/journeys/([^/]+)/legs/([^/]+)/progress$');
final _visitPath = RegExp(r'^/api/trips/([^/]+)/stops/([^/]+)/visit$');
final _reviewPath = RegExp(r'^/api/trips/([^/]+)/stops/([^/]+)/reviews/([^/]+)$');
final _diaryPath = RegExp(r'^/api/trips/([^/]+)/diary(?:/([^/]+))?$');

/// Viaggio interessato da una modifica, se il percorso è di un viaggio.
String? tripOfPath(String path) => RegExp(r'^/api/trips/([^/]+)/').firstMatch(path)?.group(1);

/// Applica offline una modifica al viaggio salvato. Sono possibili solo quelle che non richiedono di ricalcolare
/// i percorsi: dettagli di una tappa, titolo/note/ora di partenza della giornata, ritardo del gruppo, eliminazione di
/// una tappa, spese, budget, liste, proposte e voti, dettagli di spostamenti e tratte (non luoghi, orari né chi viaggia),
/// "ci siamo stati",
/// voti alle tappe, diario e promemoria dei conti.
/// Restituisce null se la modifica richiede la connessione.
///
/// [at] è quando la modifica è stata fatta (di solito adesso): riapplicandola più tardi le ore scritte non cambiano.
OfflineEdit? applyOffline(Map<String, dynamic> cachedTrip, String method, String path, Map<String, dynamic>? body, {DateTime? at}) {
  _now = (at ?? DateTime.now()).toUtc().toIso8601String();
  final trip = mutableJson(cachedTrip);
  final days = [for (final d in trip['days'] as List) d as Map<String, dynamic>];

  if (_expensesPath.firstMatch(path) case final m?) return _expenseOffline(trip, method, m.group(2), body);
  if (_checklistPath.firstMatch(path) case final m?) return _checklistOffline(trip, method, m.group(2), m.group(3), body);
  if (_proposalsPath.firstMatch(path) case final m?) return _proposalOffline(trip, method, m.group(2), m.group(3), m.group(4), body);
  if (_journeyLegPath.firstMatch(path) case final m? when method == 'PUT' && body != null) return _journeyLegOffline(trip, m.group(2)!, m.group(3)!, body);
  if (_progressPath.firstMatch(path) case final m? when method == 'PUT' && body != null) return _progressOffline(trip, m.group(2)!, m.group(3)!, body);
  if (_journeyPath.firstMatch(path) case final m? when method == 'PUT' && body != null) return _journeyOffline(trip, m.group(2)!, body);
  if (_visitPath.firstMatch(path) case final m?) return _visitOffline(trip, days, method, m.group(2)!);
  if (_reviewPath.firstMatch(path) case final m?) return _reviewOffline(trip, days, method, m.group(2)!, m.group(3)!, body);
  if (_diaryPath.firstMatch(path) case final m?) return _diaryOffline(trip, days, method, m.group(2), body);
  if (_budgetPath.hasMatch(path) && method == 'PUT') {
    // Come sul server: senza totale né categorie il budget si toglie.
    final categories = (body?['categories'] as List?) ?? const [];
    trip['budget'] = body == null || body['total'] == null && categories.isEmpty
        ? null
        : {'total': body['total'], 'perPerson': body['perPerson'] ?? false, 'categories': categories};
    return OfflineEdit(trip, l10n.offlineEditBudget);
  }
  if (_debtRemindersPath.hasMatch(path) && method == 'PUT' && body?['days'] is int) {
    trip['debtReminderDays'] = body!['days'];
    return OfflineEdit(trip, l10n.offlineEditDebtReminders);
  }

  if (_stopPath.firstMatch(path) case final m?) {
    final stopId = m.group(2)!;
    final day = days.where((d) => (d['stops'] as List).any((s) => (s as Map)['id'] == stopId)).firstOrNull;
    if (day == null) return null;
    final stops = day['stops'] as List;
    final index = stops.indexWhere((s) => (s as Map)['id'] == stopId);
    final stop = stops[index] as Map<String, dynamic>;

    if (method == 'PUT' && body != null) {
      stop
        ..['name'] = body['name'] ?? stop['name']
        ..['durationMinutes'] = body['durationMinutes'] ?? stop['durationMinutes']
        ..['fixedTime'] = body['fixedTime']
        ..['notes'] = _clean(body['notes'])
        ..['openingHours'] = _clean(body['openingHours']);
      if (body['outdoor'] case final bool outdoor) stop['outdoor'] = outdoor;
      // Gli orari di apertura si ricontrollano sul server.
      if (body['openingHours'] != null) stop['opening'] = null;
      if (!reschedule(day, trip)) return null;
      return OfflineEdit(trip, l10n.offlineEditStop('${stop['name']}'));
    }
    if (method == 'DELETE') {
      stops.removeAt(index);
      // La tratta verso la tappa successiva partiva da quella eliminata: va ricalcolata online.
      if (index < stops.length) (stops[index] as Map<String, dynamic>)['leg'] = null;
      if (index == stops.length && day['end'] is Map) (day['end'] as Map<String, dynamic>)['leg'] = null;
      // Uno spostamento messo dopo la tappa eliminata cambia posto: si ricalcola online.
      if ((day['journeys'] as List? ?? const []).isNotEmpty) return null;
      if (!reschedule(day, trip)) return null;
      return OfflineEdit(trip, l10n.offlineDeleteStop('${stop['name']}'));
    }
    return null;
  }

  if (_delayPath.firstMatch(path) case final m?) {
    final day = days.where((d) => d['id'] == m.group(2)).firstOrNull;
    if (day == null) return null;
    final minutes = method == 'DELETE' ? 0 : (body?['minutes'] as int? ?? 0);
    final from = body?['fromStopId'] as String?;
    if (minutes != 0 && !(day['stops'] as List).any((s) => (s as Map)['id'] == from)) return null;
    day['delay'] = minutes == 0 ? null : {'fromStopId': from, 'minutes': minutes};
    if (!reschedule(day, trip)) return null;
    return OfflineEdit(trip, minutes == 0 ? l10n.offlineDelayCleared : l10n.offlineDelaySet(Fmt.duration(minutes.abs())));
  }

  if (_dayPath.firstMatch(path) case final m? when method == 'PATCH' && body != null) {
    final day = days.where((d) => d['id'] == m.group(2)).firstOrNull;
    if (day == null) return null;
    // Mezzo predefinito, partenza e arrivo cambiano i percorsi: servono online.
    if (body['defaultMode'] != null && body['defaultMode'] != day['defaultMode']) return null;
    if (!_sameAnchor(body['start'], day['startSetting']) || !_sameAnchor(body['end'], day['endSetting'])) return null;
    // Uno spostamento che parte e arriva oggi apre la giornata se parte prima dell'ora d'inizio, altrimenti la chiude:
    // cambiando l'ora può cambiare posto, e partenza e arrivo si calcolano online.
    final startTime = (body['startTime'] ?? day['startTime']) as String;
    if (startTime != day['startTime'] && (day['journeys'] as List? ?? const []).any((j) => (j as Map)['inbound'] != true)) return null;
    day
      ..['title'] = _clean(body['title'])
      ..['notes'] = _clean(body['notes'])
      ..['startTime'] = startTime;
    if (day['start'] is Map && !(day['journeys'] as List? ?? const []).any((j) => (j as Map)['inbound'] != true && j['position'] == 0)) {
      (day['start'] as Map<String, dynamic>)['minute'] = _startMinute(day);
    }
    if (!reschedule(day, trip)) return null;
    return OfflineEdit(trip, l10n.offlineEditDay(Fmt.longDate(DateTime.parse(day['date'] as String))));
  }
  return null;
}

/// Spese: si possono aggiungere (con l'id generato dal client), modificare ed eliminare anche offline.
OfflineEdit? _expenseOffline(Map<String, dynamic> trip, String method, String? expenseId, Map<String, dynamic>? body) {
  final expenses = (trip['expenses'] as List?) ?? (trip['expenses'] = <dynamic>[]);
  final index = expenseId == null ? -1 : expenses.indexWhere((e) => (e as Map)['id'] == expenseId);

  if (method == 'DELETE' && index >= 0) {
    final removed = expenses.removeAt(index) as Map;
    for (final a in (trip['attachments'] as List? ?? const [])) {
      if ((a as Map)['expenseId'] == expenseId) a['expenseId'] = null;
    }
    return OfflineEdit(trip, l10n.offlineDeleteExpense('${removed['description']}'));
  }
  if (body == null || body['amount'] is! num || (body['description'] as String?)?.trim().isEmpty != false) return null;

  final members = {for (final m in trip['members'] as List) (m as Map)['userId']: m['displayName']};
  final previous = index >= 0 ? expenses[index] as Map<String, dynamic> : null;
  // Nomi anche di chi non partecipa più ma era già nella spesa (in un rimborso: in una spesa del viaggio, come sul server).
  Map<Object?, Object?> people(Map e) => {
        (e['paidBy'] as Map)['userId']: (e['paidBy'] as Map)['displayName'],
        for (final p in e['splitBetween'] as List) (p as Map)['userId']: p['displayName'],
      };
  final known = <Object?, Object?>{
    if (body['category'] == 'Settlement') for (final e in expenses) ...people(e as Map),
    if (previous != null) ...people(previous),
    ...members,
  };
  Map<String, dynamic> person(Object? id) => {'userId': id, 'displayName': known[id] ?? l10n.formerMember, 'isMember': members.containsKey(id)};

  final tripCurrency = trip['currency'] as String;
  final currency = ((body['currency'] as String?)?.trim().toUpperCase()).nullIfEmpty ?? tripCurrency;
  final rate = currency == tripCurrency ? 1.0 : (body['exchangeRate'] as num?)?.toDouble();
  if (rate == null || rate <= 0 || !known.containsKey(body['paidByUserId'])) return null;
  final split = [for (final id in (body['splitBetween'] as List?) ?? const []) id];
  final amount = (body['amount'] as num).toDouble();

  final expense = <String, dynamic>{
    'id': previous?['id'] ?? body['id'],
    'description': (body['description'] as String).trim(),
    'category': body['category'] ?? 'Other',
    'amount': amount,
    'currency': currency,
    'exchangeRate': rate,
    'amountInTripCurrency': _converted(amount, rate),
    'paidBy': person(body['paidByUserId']),
    'splitBetween': [for (final id in split.isEmpty ? members.keys : split) person(id)],
    'splitMode': split.isEmpty ? 'Equal' : body['splitMode'] ?? 'Equal',
    'splitWeights': split.isEmpty ? const <double>[] : body['splitWeights'] ?? const <double>[],
    'date': body['date'],
    'dayId': body['dayId'],
    'stopId': body['stopId'],
    'journeyLegId': body['journeyLegId'],
    'notes': _clean(body['notes']),
    'createdAt': previous?['createdAt'] ?? _now,
  };
  if (method == 'POST' && expenseId == null && expense['id'] != null) {
    // Già sul server (risposta persa): resta una sola.
    expenses.removeWhere((e) => (e as Map)['id'] == expense['id']);
    expenses.add(expense);
    return OfflineEdit(trip, l10n.offlineNewExpense('${expense['description']}'));
  }
  if (method == 'PUT' && index >= 0) {
    expenses[index] = expense;
    return OfflineEdit(trip, l10n.offlineEditExpense('${expense['description']}'));
  }
  return null;
}

/// Liste: voci nuove (con l'id generato dal client, anche più insieme da una lista modello), modifiche, eliminazioni,
/// ordine e spunte anche offline.
OfflineEdit? _checklistOffline(Map<String, dynamic> trip, String method, String? itemId, String? doneFor, Map<String, dynamic>? body) {
  final items = (trip['checklist'] as List?) ?? (trip['checklist'] = <dynamic>[]);
  final members = {for (final m in trip['members'] as List) (m as Map)['userId']: m['displayName']};
  Map<String, dynamic>? person(Object? id, [Map? previous]) => id == null
      ? null
      : {'userId': id, 'displayName': members[id] ?? (previous?['userId'] == id ? previous!['displayName'] : null) ?? l10n.formerMember, 'isMember': members.containsKey(id)};
  List<Map<String, dynamic>> ofKind(Object? kind) =>
      [for (final i in items) if ((i as Map)['kind'] == kind) i as Map<String, dynamic>]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
  void renumber(List<Map<String, dynamic>> ordered) {
    for (final (i, item) in ordered.indexed) {
      item['position'] = i;
    }
  }

  if (itemId == 'order') {
    if (method != 'PUT' || body == null) return null;
    final ordered = ofKind(body['kind']);
    final ids = [for (final id in body['itemIds'] as List? ?? const []) id];
    if (ids.length != ordered.length || !ordered.every((i) => ids.contains(i['id']))) return null;
    renumber([for (final id in ids) ordered.firstWhere((i) => i['id'] == id)]);
    return OfflineEdit(trip, l10n.offlineReorderChecklist);
  }

  /// Voce come la restituirebbe il server, nuova o al posto di [previous].
  Map<String, dynamic> itemFrom(Map<String, dynamic> body, String text, Map<String, dynamic>? previous) {
    final kind = body['kind'] ?? previous?['kind'];
    final perPerson = body['perPerson'] == true;
    final samePerPerson = previous != null && previous['perPerson'] == perPerson;
    return {
      'id': previous?['id'] ?? body['id'],
      'kind': kind,
      'text': text,
      'notes': _clean(body['notes']),
      'assignee': person(body['assigneeUserId'], previous?['assignee'] as Map?),
      'dueDate': body['dueDate'],
      'perPerson': perPerson,
      'position': previous != null && previous['kind'] == kind ? previous['position'] : ofKind(kind).where((i) => i['id'] != previous?['id']).length,
      // Cambiando il modo di spuntare si riparte da zero, come sul server.
      'doneBy': samePerPerson ? previous['doneBy'] : null,
      'doneAt': samePerPerson ? previous['doneAt'] : null,
      'checkedBy': samePerPerson ? previous['checkedBy'] : const <dynamic>[],
      'createdAt': previous?['createdAt'] ?? _now,
    };
  }

  if (itemId == 'batch') {
    // Come sul server: si saltano le voci con un id già presente o con lo stesso testo nella stessa lista.
    if (method != 'POST' || body == null) return null;
    String sameText(Map item) => '${item['kind']}|${(item['text'] as String).trim().toLowerCase()}';
    final ids = {for (final i in items) (i as Map)['id']};
    final texts = {for (final i in items) sameText(i as Map)};
    var added = 0;
    for (final raw in body['items'] as List? ?? const []) {
      final entry = (raw as Map).cast<String, dynamic>();
      final text = (entry['text'] as String?)?.trim();
      if (text == null || text.isEmpty || entry['id'] == null || entry['kind'] == null) return null;
      if (ids.contains(entry['id']) || !texts.add(sameText({...entry, 'text': text}))) continue;
      items.add(itemFrom(entry, text, null));
      ids.add(entry['id']);
      added++;
    }
    return OfflineEdit(trip, l10n.offlineAddChecklistItems(added));
  }

  final index = itemId == null ? -1 : items.indexWhere((i) => (i as Map)['id'] == itemId);
  final previous = index >= 0 ? items[index] as Map<String, dynamic> : null;

  if (doneFor != null) {
    if (previous == null) return null;
    final done = method == 'PUT';
    if (previous['perPerson'] == true) {
      final checked = [for (final p in previous['checkedBy'] as List? ?? const []) if ((p as Map)['userId'] != doneFor) p];
      previous['checkedBy'] = [...checked, if (done) person(doneFor)];
    } else {
      previous['doneBy'] = done ? previous['doneBy'] ?? person(doneFor) : null;
      previous['doneAt'] = done ? previous['doneAt'] ?? _now : null;
    }
    return OfflineEdit(trip, done ? l10n.offlineCheckItem('${previous['text']}') : l10n.offlineUncheckItem('${previous['text']}'));
  }

  if (method == 'DELETE' && previous != null) {
    items.removeAt(index);
    renumber(ofKind(previous['kind']));
    return OfflineEdit(trip, l10n.offlineDeleteChecklistItem('${previous['text']}'));
  }
  final text = (body?['text'] as String?)?.trim();
  if (body == null || text == null || text.isEmpty) return null;

  final kind = body['kind'] ?? previous?['kind'];
  final item = itemFrom(body, text, previous);
  if (method == 'POST' && itemId == null && item['id'] != null) {
    if (!items.any((i) => (i as Map)['id'] == item['id'])) items.add(item);
    return OfflineEdit(trip, l10n.offlineNewChecklistItem(text));
  }
  if (method == 'PUT' && previous != null) {
    items[index] = item;
    if (previous['kind'] != kind) renumber(ofKind(previous['kind']));
    return OfflineEdit(trip, l10n.offlineEditChecklistItem(text));
  }
  return null;
}

/// Proposte: nuove (con gli id generati dal client), modificate, eliminate, opzioni, voti, chiusura e riapertura.
/// Trasformare la scelta in tappa richiede la connessione (percorsi).
OfflineEdit? _proposalOffline(Map<String, dynamic> trip, String method, String? proposalId, String? part, String? partId, Map<String, dynamic>? body) {
  final proposals = (trip['proposals'] as List?) ?? (trip['proposals'] = <dynamic>[]);
  final members = {for (final m in trip['members'] as List) (m as Map)['userId']: m['displayName']};
  Map<String, dynamic> person(Object? id) => {'userId': id, 'displayName': members[id] ?? l10n.formerMember, 'isMember': members.containsKey(id)};
  final now = _now;
  Map<String, dynamic>? option(Object? json, Object? author) {
    final o = json is Map ? json : null;
    final text = (o?['text'] as String?)?.trim();
    if (o == null || o['id'] == null || text == null || text.isEmpty) return null;
    final place = o['latitude'] != null && o['longitude'] != null;
    return {
      'id': o['id'],
      'text': text,
      'latitude': place ? o['latitude'] : null,
      'longitude': place ? o['longitude'] : null,
      'address': place ? _clean(o['address']) : null,
      'category': place ? o['category'] ?? 'Other' : null,
      'note': _clean(o['note']),
      'createdBy': person(author),
      'votes': const <dynamic>[],
    };
  }

  if (proposalId == null) {
    if (method != 'POST' || body == null || body['id'] == null) return null;
    final question = (body['question'] as String?)?.trim();
    final author = body['createdByUserId'];
    final options = [for (final o in body['options'] as List? ?? const []) option(o, author)];
    if (question == null || question.isEmpty || author == null || options.length < 2 || options.contains(null)) return null;
    if (proposals.any((p) => (p as Map)['id'] == body['id'])) return OfflineEdit(trip, l10n.offlineNewProposal(question));
    proposals.add({
      'id': body['id'],
      'question': question,
      'dayId': body['dayId'],
      'deadline': body['deadline'],
      'multipleChoice': body['multipleChoice'] == true,
      'createdBy': person(author),
      'createdAt': now,
      'closedAt': null,
      'closedBy': null,
      'winner': null,
      'stopId': null,
      'options': options,
    });
    return OfflineEdit(trip, l10n.offlineNewProposal(question));
  }

  final index = proposals.indexWhere((p) => (p as Map)['id'] == proposalId);
  if (index < 0) return null;
  final proposal = proposals[index] as Map<String, dynamic>;
  final question = proposal['question'] as String;
  final options = [for (final o in proposal['options'] as List) o as Map<String, dynamic>];
  final open = proposal['closedAt'] == null;

  switch ((method, part)) {
    case ('PUT', null) when body != null && open:
      final newQuestion = (body['question'] as String?)?.trim();
      if (newQuestion == null || newQuestion.isEmpty) return null;
      proposal
        ..['question'] = newQuestion
        ..['dayId'] = body['dayId']
        ..['deadline'] = body['deadline']
        ..['multipleChoice'] = body['multipleChoice'] == true;
      if (proposal['multipleChoice'] != true) {
        // Come sul server: passando al voto singolo resta il primo voto di ognuno.
        final seen = <Object?>{};
        for (final o in options) {
          o['votes'] = [for (final v in o['votes'] as List) if (seen.add((v as Map)['userId'])) v];
        }
      }
      return OfflineEdit(trip, l10n.offlineEditProposal(newQuestion));
    case ('DELETE', null):
      proposals.removeAt(index);
      return OfflineEdit(trip, l10n.offlineDeleteProposal(question));
    case ('POST', 'options') when body != null && open:
      if (options.any((o) => o['id'] == body['id'])) return OfflineEdit(trip, l10n.offlineAddOption('${body['text']}'));
      final added = option(body, body['createdByUserId']);
      if (added == null || body['createdByUserId'] == null) return null;
      proposal['options'] = [...options, added];
      return OfflineEdit(trip, l10n.offlineAddOption('${added['text']}'));
    case ('DELETE', 'options') when open && options.length > 2:
      final removed = options.where((o) => o['id'] == partId).firstOrNull;
      if (removed == null) return null;
      proposal['options'] = [for (final o in options) if (o['id'] != partId) o];
      return OfflineEdit(trip, l10n.offlineDeleteOption('${removed['text']}'));
    case ('PUT', 'votes') when body != null && open && partId != null:
      final chosen = {for (final id in body['optionIds'] as List? ?? const []) id};
      if (proposal['multipleChoice'] != true && chosen.length > 1) return null;
      for (final o in options) {
        final others = [for (final v in o['votes'] as List) if ((v as Map)['userId'] != partId) v];
        o['votes'] = [...others, if (chosen.contains(o['id'])) person(partId)];
      }
      return OfflineEdit(trip, l10n.offlineVote(question));
    case ('PUT', 'close') when body != null && open && options.any((o) => o['id'] == body['optionId']):
      proposal
        ..['closedAt'] = now
        ..['winner'] = body['optionId'];
      return OfflineEdit(trip, l10n.offlineCloseProposal(question));
    case ('DELETE', 'close') when !open:
      proposal
        ..['closedAt'] = null
        ..['closedBy'] = null
        ..['winner'] = null
        ..['stopId'] = null;
      return OfflineEdit(trip, l10n.offlineReopenProposal(question));
  }
  return null;
}

/// Tratte: offline si cambiano solo i dettagli (compagnia, numero, prenotazione, posti, terminal, note, tariffa e orari di
/// parcheggi e noleggi, dove è rimasta l'auto, la sosta dell'andata); tipo, luoghi, orari, durate, anticipi e chi viaggia
/// cambiano gli orari e le giornate e servono online.
OfflineEdit? _journeyLegOffline(Map<String, dynamic> trip, String journeyId, String legId, Map<String, dynamic> body) {
  final journey = (trip['journeys'] as List? ?? const []).where((j) => (j as Map)['id'] == journeyId).firstOrNull as Map<String, dynamic>?;
  final leg = (journey?['legs'] as List? ?? const []).where((l) => (l as Map)['id'] == legId).firstOrNull as Map<String, dynamic>?;
  if (journey == null || leg == null) return null;
  bool same(String key) => (body[key] ?? _neutral(key)) == (leg[key] ?? _neutral(key));
  bool samePoint(String key) {
    final a = body[key] as Map?;
    final b = leg[key] as Map;
    if (a == null) return false;
    if (b['homeUserId'] != null || a['homeUserId'] != null) return a['homeUserId'] == b['homeUserId'];
    return a['name'] == b['name'] && a['latitude'] == b['latitude'] && a['longitude'] == b['longitude'];
  }

  if (!same('kind') || !samePoint('from') || !samePoint('to')) return null;
  for (final key in const ['driverId', 'departureDate', 'departureTime', 'arrivalDate', 'arrivalTime', 'advanceMinutes', 'exitMinutes', 'minConnectionMinutes',
    'checkedBaggage', 'delayMinutes', 'durationMinutes', 'shuttle', 'shuttleMinutes']) {
    if (!same(key)) return null;
  }
  final passengers = {for (final id in body['passengerIds'] as List? ?? const []) id};
  final current = {for (final id in leg['passengerIds'] as List? ?? const []) id};
  if (passengers.length != current.length || !passengers.containsAll(current)) return null;
  leg
    ..['carrier'] = _clean(body['carrier'])
    ..['number'] = _clean(body['number'])
    ..['bookingCode'] = _clean(body['bookingCode'])
    ..['seats'] = _clean(body['seats'])
    ..['terminal'] = _clean(body['terminal'])
    ..['notes'] = _clean(body['notes'])
    ..['checkInHours'] = body['checkInHours']
    ..['checkInUrl'] = _clean(body['checkInUrl'])
    ..['baggageAllowance'] = _clean(body['baggageAllowance']);
  // Come sul server: tariffa e orari solo per parcheggi e noleggi, il posto dell'auto solo dove la si lascia, la sosta
  // dell'andata solo riprendendo l'auto o riconsegnando il noleggio (e se è nel viaggio).
  final kind = leg['kind'];
  final desk = const {'ParkingDrop', 'ParkingPickup', 'RentalPickup', 'RentalReturn'}.contains(kind);
  final parked = kind == 'ParkingDrop';
  final pairedKind = switch (kind) { 'ParkingPickup' => 'ParkingDrop', 'RentalReturn' => 'RentalPickup', _ => null };
  final paired = body['pairedLegId'];
  final pairable = pairedKind != null &&
      (trip['journeys'] as List).any((j) => ((j as Map)['legs'] as List? ?? const []).any((l) => (l as Map)['id'] == paired && l['kind'] == pairedKind));
  if (paired != null && !pairable) return null;
  leg
    ..['rate'] = desk ? _clean(body['rate']) : null
    ..['openingHours'] = desk ? _clean(body['openingHours']) : null
    ..['parkingLevel'] = parked ? _clean(body['parkingLevel']) : null
    ..['parkingSpot'] = parked ? _clean(body['parkingSpot']) : null
    ..['parkingTicket'] = parked ? _clean(body['parkingTicket']) : null
    ..['parkingNote'] = parked ? _clean(body['parkingNote']) : null
    ..['pairedLegId'] = pairable ? paired : null;
  return OfflineEdit(trip, l10n.offlineEditTransfer('${leg['from']['name']}', '${leg['to']['name']}'));
}

/// Passo fatto in Oggi, anche senza rete: si segna per chi lo invia, con l'ora in cui l'ha segnato.
OfflineEdit? _progressOffline(Map<String, dynamic> trip, String journeyId, String legId, Map<String, dynamic> body) {
  final journey = (trip['journeys'] as List? ?? const []).where((j) => (j as Map)['id'] == journeyId).firstOrNull as Map<String, dynamic>?;
  final leg = (journey?['legs'] as List? ?? const []).where((l) => (l as Map)['id'] == legId).firstOrNull as Map<String, dynamic>?;
  final userId = body['userId'] as String?;
  if (leg == null || userId == null || body['done'] is! bool) return null;
  final passengers = leg['passengerIds'] as List? ?? const [];
  if (passengers.isNotEmpty && !passengers.contains(userId)) return null;
  final doneBy = (leg['doneBy'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  if (body['done'] == true) {
    doneBy.putIfAbsent(userId, () => body['at'] ?? _now);
  } else {
    doneBy.remove(userId);
  }
  leg['doneBy'] = doneBy;
  final kind = leg['number'] ?? leg['kind'];
  return OfflineEdit(trip, body['done'] == true ? l10n.offlineStepDone('$kind') : l10n.offlineStepUndone('$kind'));
}

/// Valore che vale come "assente" per i campi delle tratte.
Object? _neutral(String key) => switch (key) {
      'checkedBaggage' || 'shuttle' => false,
      'delayMinutes' => 0,
      _ => null,
    };

/// Spostamento: offline si cambiano titolo, note e indicazioni per il ritrovo; giorno e ora del ritrovo servono online.
OfflineEdit? _journeyOffline(Map<String, dynamic> trip, String journeyId, Map<String, dynamic> body) {
  final journey = (trip['journeys'] as List? ?? const []).where((j) => (j as Map)['id'] == journeyId).firstOrNull as Map<String, dynamic>?;
  if (journey == null) return null;
  if (body['meetingTime'] != journey['meetingTime']) return null;
  if (body['date'] != null && body['date'] != journey['date']) return null;
  journey
    ..['title'] = _clean(body['title'])
    ..['notes'] = _clean(body['notes'])
    ..['meetingNote'] = _clean(body['meetingNote']);
  return OfflineEdit(trip, l10n.offlineEditJourney('${journey['title'] ?? ''}'.isEmpty ? l10n.journeyUntitled : '${journey['title']}'));
}

extension on String? {
  String? get nullIfEmpty => this == null || this!.isEmpty ? null : this;
}

/// Ricalcola gli orari della giornata a cascata come il server, con le durate delle tratte già note
/// (una tratta mancante conta 0 finché non viene ricalcolata) e il ritardo del gruppo, se c'è.
/// Ricalcola gli orari delle tappe di [day] con le tratte già note. Gli spostamenti con biglietti o partenza fissa
/// fanno ripartire l'orologio dal loro arrivo; con uno senza (gli orari dipendono dalle tappe prima) serve il server e
/// si restituisce false.
bool reschedule(Map<String, dynamic> day, [Map<String, dynamic>? trip]) {
  final stops = day['stops'] as List;
  final journeys = [
    for (final j in day['journeys'] as List? ?? const [])
      if ((j as Map)['inbound'] != true) j as Map<String, dynamic>,
  ]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
  for (final j in journeys) {
    final full = (trip?['journeys'] as List? ?? const []).where((t) => (t as Map)['id'] == j['journeyId']).firstOrNull as Map?;
    if (full?['anchored'] != true) return false;
  }
  var clock = _startMinute(day);
  final delay = day['delay'] as Map<String, dynamic>?;
  // Eliminata la tappa da cui valeva, il ritardo non vale più (come sul server).
  if (delay != null && !stops.any((s) => (s as Map)['id'] == delay['fromStopId'])) day['delay'] = null;
  void journeysAt(int index) {
    for (final j in journeys.where((j) => j['position'] == index)) {
      final approach = (j['approachLeg'] as Map?)?['durationMinutes'] as int?;
      if (index > 0) {
        final arrival = clock + (approach ?? 0);
        if (j['approachArrivalMinute'] != null || approach != null) j['approachArrivalMinute'] = arrival;
        j['lateMinutes'] = (arrival - (j['leaveByMinute'] as int)).clamp(0, 1 << 30);
      }
      final ready = j['readyMinute'] as int;
      clock = index == 0 ? (clock > ready ? clock : ready) : (ready < 0 ? _startMinute(day) : ready);
    }
  }

  for (var i = 0; i < stops.length; i++) {
    journeysAt(i);
    final stop = stops[i] as Map<String, dynamic>;
    final leg = stop['leg'] as Map<String, dynamic>?;
    // La tratta verso una tappa c'è solo se c'è un punto da cui arrivare (tappa prima, partenza, spostamento).
    clock += (leg?['durationMinutes'] as int?) ?? 0;
    if (day['delay'] case {'fromStopId': final String from, 'minutes': final int minutes} when from == stop['id']) {
      clock = (clock + minutes).clamp(0, 1 << 30);
    }

    var wait = 0, late = 0;
    if (stop['fixedTime'] case final String fixed) {
      final fixedMinute = fixedMinuteOf(clock, _minutes(fixed));
      if (clock <= fixedMinute) {
        wait = fixedMinute - clock;
      } else {
        late = clock - fixedMinute;
      }
      clock += wait;
    }
    final duration = stop['durationMinutes'] as int;
    stop
      ..['arrivalMinute'] = clock
      ..['departureMinute'] = clock + duration
      ..['waitMinutes'] = wait
      ..['lateMinutes'] = late;
    clock += duration;
  }
  journeysAt(stops.length);
  if (day['end'] case final Map<String, dynamic> end) {
    end['minute'] = clock + ((end['leg'] as Map?)?['durationMinutes'] as int? ?? 0);
  }
  return true;
}

int _startMinute(Map<String, dynamic> day) {
  final chosen = _minutes(day['startTime'] as String);
  final earliest = day['earliestStartMinute'] as int?;
  return earliest != null && earliest > chosen ? earliest.clamp(0, 23 * 60 + 59) : chosen;
}

int _minutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

String? _clean(Object? value) {
  final text = (value as String?)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// La partenza/l'arrivo inviati coincidono con quelli attuali (o non sono stati inviati).
bool _sameAnchor(Object? sent, Object? current) {
  if (sent == null) return true;
  final a = sent as Map;
  final b = (current as Map?) ?? const {'kind': 'Auto'};
  return a['kind'] == b['kind'] &&
      a['lodgingId'] == b['lodgingId'] &&
      a['placeId'] == null &&
      a['latitude'] == b['latitude'] &&
      a['longitude'] == b['longitude'];
}

Map<String, dynamic>? _stopById(List<Map<String, dynamic>> days, String stopId) => [
      for (final d in days)
        for (final s in d['stops'] as List) s as Map<String, dynamic>,
    ].where((s) => s['id'] == stopId).firstOrNull;

Map<String, dynamic> _personOf(Map<String, dynamic> trip, Object? userId) {
  final member = (trip['members'] as List).where((m) => (m as Map)['userId'] == userId).firstOrNull as Map?;
  return {'userId': userId, 'displayName': member?['displayName'] ?? l10n.formerMember, 'isMember': member != null};
}

/// "Ci siamo stati": offline non si sa chi l'ha segnato (lo dice il server alla sincronizzazione).
OfflineEdit? _visitOffline(Map<String, dynamic> trip, List<Map<String, dynamic>> days, String method, String stopId) {
  final stop = _stopById(days, stopId);
  if (stop == null) return null;
  final visited = method == 'PUT';
  stop['visit'] = visited ? stop['visit'] ?? {'userId': null, 'at': _now} : null;
  return OfflineEdit(trip, visited ? l10n.offlineVisitStop('${stop['name']}') : l10n.offlineUnvisitStop('${stop['name']}'));
}

/// Voto personale a una tappa: sostituisce quello precedente della stessa persona.
OfflineEdit? _reviewOffline(Map<String, dynamic> trip, List<Map<String, dynamic>> days, String method, String stopId, String userId, Map<String, dynamic>? body) {
  final stop = _stopById(days, stopId);
  if (stop == null) return null;
  final reviews = (trip['reviews'] as List?) ?? (trip['reviews'] = <dynamic>[]);
  bool mine(Object? r) => (r as Map)['stopId'] == stopId && (r['user'] as Map)['userId'] == userId;
  if (method == 'DELETE') {
    reviews.removeWhere(mine);
    return OfflineEdit(trip, l10n.offlineDeleteReview('${stop['name']}'));
  }
  final rating = body?['rating'];
  if (method != 'PUT' || rating is! int || rating < 1 || rating > 5) return null;
  final review = {
    'stopId': stopId,
    'user': _personOf(trip, userId),
    'rating': rating,
    'comment': _clean(body!['comment']),
    'updatedAt': _now,
  };
  final index = reviews.indexWhere(mine);
  if (index >= 0) {
    reviews[index] = review;
  } else {
    reviews.add(review);
  }
  return OfflineEdit(trip, l10n.offlineReviewStop('${stop['name']}'));
}

/// Importo nella valuta del viaggio, arrotondato come fa il server: sulle cifre decimali, non sui numeri binari (1,005
/// sta in memoria come 1,00499… e perderebbe un centesimo).
double _converted(double amount, double rate) {
  const decimals = 12;
  final scaled = BigInt.from((amount * 100).round()) * BigInt.parse(rate.toStringAsFixed(decimals).replaceFirst('.', ''));
  final unit = BigInt.from(10).pow(decimals);
  return ((scaled + unit ~/ BigInt.two) ~/ unit).toInt() / 100;
}

/// Diario: voci nuove (id generato dal client, autore indicato dall'app), modificate ed eliminate.
OfflineEdit? _diaryOffline(Map<String, dynamic> trip, List<Map<String, dynamic>> days, String method, String? entryId, Map<String, dynamic>? body) {
  final entries = (trip['diary'] as List?) ?? (trip['diary'] = <dynamic>[]);
  final now = _now;
  final text = _clean(body?['text']);
  if (method == 'POST' && entryId == null) {
    if (body == null || text == null || body['id'] == null || body['userId'] == null || !days.any((d) => d['id'] == body['dayId'])) return null;
    if (!entries.any((e) => (e as Map)['id'] == body['id'])) {
      entries.add({'id': body['id'], 'dayId': body['dayId'], 'author': _personOf(trip, body['userId']), 'text': text, 'createdAt': now, 'updatedAt': now});
    }
    return OfflineEdit(trip, l10n.offlineNewDiaryEntry);
  }
  final index = entries.indexWhere((e) => (e as Map)['id'] == entryId);
  if (method == 'DELETE') {
    if (index >= 0) entries.removeAt(index);
    return OfflineEdit(trip, l10n.offlineDeleteDiaryEntry);
  }
  if (method != 'PUT' || index < 0 || text == null) return null;
  (entries[index] as Map<String, dynamic>)
    ..['text'] = text
    ..['updatedAt'] = now;
  return OfflineEdit(trip, l10n.offlineEditDiaryEntry);
}
