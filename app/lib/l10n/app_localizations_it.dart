// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'Travel Planner';

  @override
  String get commonRetry => 'Riprova';

  @override
  String get commonCancel => 'Annulla';

  @override
  String get commonClose => 'Chiudi';

  @override
  String get commonSave => 'Salva';

  @override
  String get commonDelete => 'Elimina';

  @override
  String get navTrips => 'Viaggi';

  @override
  String get navPlaces => 'Luoghi';

  @override
  String get navUsers => 'Utenti';

  @override
  String get navAccount => 'Account';

  @override
  String get navNotifications => 'Notifiche';

  @override
  String get notificationsTitle => 'Notifiche';

  @override
  String get notificationsMarkAllRead => 'Segna tutte come lette';

  @override
  String get notificationsEmptyTitle => 'Nessuna notifica';

  @override
  String get notificationsEmptyBody =>
      'Qui trovi le modifiche degli altri ai viaggi a cui partecipi e le spese che ti riguardano.';

  @override
  String get notificationsLoadMore => 'Mostra le precedenti';

  @override
  String notifTripChanged(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ha fatto $count modifiche al programma',
      one: 'ha modificato il programma',
    );
    return '$actor $_temp0';
  }

  @override
  String notifMemberAdded(String actor, String role) {
    return '$actor ti ha aggiunto al viaggio ($role)';
  }

  @override
  String notifRoleChanged(String actor, String role) {
    return '$actor ha cambiato il tuo ruolo: $role';
  }

  @override
  String notifMemberRemoved(String actor) {
    return '$actor ti ha tolto dal viaggio';
  }

  @override
  String notifExpenseAdded(String actor, String subject, String amount) {
    return '$actor ha aggiunto la spesa “$subject” ($amount)';
  }

  @override
  String notifExpenseChanged(String actor, String subject, String amount) {
    return '$actor ha modificato la spesa “$subject” ($amount)';
  }

  @override
  String notifExpenseDeleted(String actor, String subject) {
    return '$actor ha eliminato la spesa “$subject”';
  }

  @override
  String notifAttachmentAdded(String actor, String subject) {
    return '$actor ha caricato “$subject”';
  }

  @override
  String notifTripDeleted(String actor) {
    return '$actor ha eliminato il viaggio';
  }

  @override
  String get notifJustNow => 'adesso';

  @override
  String notifMinutesAgo(int minutes) {
    return '$minutes min fa';
  }

  @override
  String notifHoursAgo(int hours) {
    return '$hours h fa';
  }

  @override
  String notifYesterday(String time) {
    return 'ieri, $time';
  }

  @override
  String get errorNoServer =>
      'Impossibile contattare il server. Controlla la connessione e riprova.';

  @override
  String errorGeneric(int code) {
    return 'Si è verificato un errore (codice $code). Riprova.';
  }

  @override
  String get offlineNotSaved =>
      'Sei offline e questi dati non sono salvati sul dispositivo. Riprova quando torna la connessione.';

  @override
  String get offlineNeedsConnection =>
      'Sei offline: questa modifica richiede la connessione. Da offline puoi cambiare i dettagli di tappe, giornate e spostamenti, non gli orari dei biglietti.';

  @override
  String offlineEditStop(String name) {
    return 'Modifica della tappa “$name”';
  }

  @override
  String offlineDeleteStop(String name) {
    return 'Eliminazione della tappa “$name”';
  }

  @override
  String offlineEditDay(String day) {
    return 'Modifica di $day';
  }

  @override
  String offlineDeleteExpense(String name) {
    return 'Eliminazione della spesa “$name”';
  }

  @override
  String offlineNewExpense(String name) {
    return 'Nuova spesa “$name”';
  }

  @override
  String offlineEditExpense(String name) {
    return 'Modifica della spesa “$name”';
  }

  @override
  String get formerMember => 'Ex partecipante';

  @override
  String get loginTagline => 'Luoghi, giornate e percorsi in un unico piano.';

  @override
  String get loginTitle => 'Accedi';

  @override
  String get loginHint =>
      'Entri con il tuo account di Travel Planner, lo stesso delle foto: si apre la pagina di accesso e poi torni qui.';

  @override
  String get loginInviteOnly =>
      'Se non hai ancora un account, chiedi all’amministratore di crearlo.';

  @override
  String get loginErrorUnauthorized =>
      'Il tuo account non è abilitato a Travel Planner. Chiedi all’amministratore di aggiungerti.';

  @override
  String get loginErrorExpired => 'L’accesso è scaduto. Riprova.';

  @override
  String get loginErrorDisabled =>
      'Il tuo account è stato bloccato dall’amministratore.';

  @override
  String get loginErrorUnavailable =>
      'Il servizio di accesso non risponde. Riprova tra qualche minuto.';

  @override
  String get loginErrorFailed => 'Accesso non riuscito. Riprova.';

  @override
  String get loginErrorNetwork =>
      'Server non raggiungibile. Controlla la connessione e riprova.';

  @override
  String get fieldEmail => 'Email';

  @override
  String get adminNever => 'Mai';

  @override
  String get adminManageUsers => 'Gestisci utenti';

  @override
  String adminUsersHint(String access, String admin) {
    return 'Utenti e gruppi si gestiscono nella pagina degli utenti: chi è nel gruppo «$access» può entrare, chi è in «$admin» è amministratore. Un account compare qui dopo il primo accesso. Bloccandolo qui le sue sessioni si chiudono subito.';
  }

  @override
  String get fieldName => 'Nome';

  @override
  String get fieldRole => 'Ruolo';

  @override
  String get adminLastLogin => 'Ultimo accesso';

  @override
  String adminLastLoginValue(String value) {
    return 'Ultimo accesso: $value';
  }

  @override
  String get adminActive => 'Attivo';

  @override
  String get roleUser => 'Utente';

  @override
  String get roleAdmin => 'Amministratore';

  @override
  String get accountLogoutPendingTitle => 'Uscire senza inviare le modifiche?';

  @override
  String accountLogoutPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ci sono $count modifiche fatte offline non ancora inviate: uscendo andranno perse. Torna online per inviarle.',
      one: 'C’è una modifica fatta offline non ancora inviata: uscendo andrà persa. Torna online per inviarla.',
    );
    return '$_temp0';
  }

  @override
  String get accountLogoutAnyway => 'Esci comunque';

  @override
  String get accountLogout => 'Esci';

  @override
  String get accountLanguage => 'Lingua';

  @override
  String get languageSystem => 'Dispositivo';

  @override
  String get accountTheme => 'Tema';

  @override
  String get themeSystem => 'Dispositivo';

  @override
  String get themeLight => 'Chiaro';

  @override
  String get themeDark => 'Scuro';

  @override
  String get placeCategorySight => 'Da vedere';

  @override
  String get placeCategoryMuseum => 'Museo';

  @override
  String get placeCategoryRestaurant => 'Ristorante';

  @override
  String get placeCategoryCafe => 'Caffè';

  @override
  String get placeCategoryBar => 'Bar';

  @override
  String get placeCategoryShop => 'Negozio';

  @override
  String get placeCategoryPark => 'Parco';

  @override
  String get placeCategoryViewpoint => 'Panorama';

  @override
  String get placeCategoryAccommodation => 'Alloggio';

  @override
  String get placeCategoryTransport => 'Trasporti';

  @override
  String get placeCategoryOther => 'Altro';

  @override
  String get placesDeleteTitle => 'Eliminare il luogo?';

  @override
  String placesDeleteBody(String name) {
    return '“$name” sparirà dai tuoi luoghi. Le tappe dei viaggi che lo usano restano.';
  }

  @override
  String get placesAdd => 'Aggiungi luogo';

  @override
  String get placesSearchHint => 'Cerca tra i tuoi luoghi';

  @override
  String get placesEmptyTitle => 'Nessun luogo salvato';

  @override
  String get placesEmptyBody =>
      'Salva musei, ristoranti e panorami che vuoi vedere: li ritrovi qui quando costruisci le giornate di un viaggio.';

  @override
  String get placesNoMatch => 'Nessun luogo corrisponde alla ricerca.';

  @override
  String deleteNamed(String name) {
    return 'Elimina $name';
  }

  @override
  String placesSaved(String name) {
    return '“$name” salvato nei tuoi luoghi.';
  }

  @override
  String get placesSearchOsm => 'Cerca su OpenStreetMap';

  @override
  String get placesCollectionOptional => 'Collezione (facoltativa)';

  @override
  String get placesNoCollection => 'Nessuna';

  @override
  String get placesSearchPrompt =>
      'Scrivi il nome di un luogo, una via o una città.';

  @override
  String get placesNoResults => 'Nessun risultato.';

  @override
  String get modeWalk => 'A piedi';

  @override
  String get modeBike => 'Bici';

  @override
  String get modeCar => 'Auto';

  @override
  String get modeTransit => 'Mezzi';

  @override
  String get modeWalkPhrase => 'a piedi';

  @override
  String get modeBikePhrase => 'in bici';

  @override
  String get modeCarPhrase => 'in auto';

  @override
  String get modeTransitPhrase => 'con i mezzi';

  @override
  String get roleViewer => 'Può vedere';

  @override
  String get roleEditor => 'Può modificare';

  @override
  String get roleOwner => 'Proprietario';

  @override
  String get transitBus => 'Bus';

  @override
  String get transitTram => 'Tram';

  @override
  String get transitSubway => 'Metro';

  @override
  String get transitRail => 'Treno';

  @override
  String get transitFunicular => 'Funicolare';

  @override
  String get transitFerry => 'Traghetto';

  @override
  String get transitWalk => 'A piedi';

  @override
  String get transitCableCar => 'Funivia';

  @override
  String transitThen(Object first, Object next) {
    return '$first, poi $next';
  }

  @override
  String get expenseLodging => 'Alloggio';

  @override
  String get expenseTransport => 'Trasporti';

  @override
  String get expenseFood => 'Cibo';

  @override
  String get expenseTickets => 'Biglietti e visite';

  @override
  String get expenseShopping => 'Acquisti';

  @override
  String get expenseOther => 'Altro';

  @override
  String get tripsTitle => 'I tuoi viaggi';

  @override
  String get tripsNew => 'Nuovo viaggio';

  @override
  String get tripsEmptyTitle => 'Nessun viaggio in programma';

  @override
  String get tripsEmptyBody =>
      'Crea un viaggio con le date: le giornate si preparano da sole, poi aggiungi le tappe dai tuoi luoghi.';

  @override
  String tripsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giornate',
      one: '1 giornata',
    );
    return '$_temp0';
  }

  @override
  String tripsStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe',
      one: '1 tappa',
    );
    return '$_temp0';
  }

  @override
  String tripsMembers(int count) {
    return '$count partecipanti';
  }

  @override
  String get tripsAvailableOffline => 'Disponibile offline';

  @override
  String get tripsSharedEdit => 'Condiviso con te, puoi modificarlo';

  @override
  String get tripsSharedView => 'Condiviso con te in sola lettura';

  @override
  String get tripFormDatesHelp => 'Date del viaggio';

  @override
  String get tripFormConfirm => 'Conferma';

  @override
  String get tripFormNameRequired => 'Dai un nome al viaggio.';

  @override
  String get tripFormDatesRequired => 'Scegli le date di inizio e fine.';

  @override
  String get tripFormEditTitle => 'Modifica viaggio';

  @override
  String get tripFormNameHint => 'Es. Roma in primavera';

  @override
  String get tripFormDates => 'Date';

  @override
  String get tripFormDaysHint => 'Si crea una giornata per ogni data.';

  @override
  String tripFormEditDays(int count) {
    return '$count giornate. Se sposti l’inizio, le giornate si spostano insieme alle loro tappe.';
  }

  @override
  String tripFormNewDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verranno create $count giornate.',
      one: 'Verrà creata 1 giornata.',
    );
    return '$_temp0';
  }

  @override
  String get tripFormCreate => 'Crea viaggio';

  @override
  String get tripShortenTitle => 'Accorciare il viaggio?';

  @override
  String tripShortenDays(String dates) {
    return 'Con le nuove date si tolgono le giornate del $dates.';
  }

  @override
  String get tripShortenLost => 'Si eliminano:';

  @override
  String tripShortenDiary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci del diario',
      one: '1 voce del diario',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenNotes => 'titolo e note della giornata';

  @override
  String tripShortenLodgings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pernottamenti',
      one: '1 pernottamento',
    );
    return '$_temp0';
  }

  @override
  String tripShortenTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spostamenti',
      one: '1 spostamento',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenUnlinked => 'Restano nel viaggio, senza giornata:';

  @override
  String tripShortenExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spese',
      one: '1 spesa',
    );
    return '$_temp0';
  }

  @override
  String tripShortenDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documenti',
      one: '1 documento',
    );
    return '$_temp0';
  }

  @override
  String tripShortenProposals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proposte',
      one: '1 proposta',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenHint =>
      'Per tenerli, annulla e spostali prima in una giornata che resta.';

  @override
  String get tripShortenConfirm => 'Accorcia';

  @override
  String get membersTitle => 'Partecipanti';

  @override
  String get membersIntro =>
      'Chi partecipa vede il viaggio. Chi può modificare aggiunge e sposta le tappe; il proprietario gestisce anche i partecipanti.';

  @override
  String get membersAddPerson => 'Aggiungi una persona';

  @override
  String get membersNeedsAccount =>
      'Deve avere già un account: gli account li crea l’amministratore.';

  @override
  String get membersAdd => 'Aggiungi';

  @override
  String membersYou(String name) {
    return '$name (tu)';
  }

  @override
  String membersChangeRole(String name) {
    return 'Cambia ruolo di $name';
  }

  @override
  String get membersLeave => 'Esci dal viaggio';

  @override
  String get membersRemove => 'Rimuovi dal viaggio';

  @override
  String get membersLeaveShort => 'Esci';

  @override
  String get tripSomeoneElse => 'Un altro partecipante';

  @override
  String tripUpdatedBy(String name) {
    return '$name ha aggiornato il viaggio';
  }

  @override
  String get tripDeletedTitle => 'Il viaggio è stato eliminato';

  @override
  String get tripRevokedTitle => 'Non partecipi più a questo viaggio';

  @override
  String get tripDeletedBody =>
      'Un proprietario ha eliminato il viaggio con tutte le giornate e le tappe.';

  @override
  String get tripRevokedBody =>
      'Un proprietario ti ha tolto dai partecipanti: il viaggio non è più visibile per te.';

  @override
  String get tripBackToTrips => 'Torna ai viaggi';

  @override
  String get tripDeleteTitle => 'Eliminare il viaggio?';

  @override
  String tripDeleteBody(String name) {
    return '“$name” verrà eliminato con tutte le giornate e le tappe, anche per gli altri partecipanti.';
  }

  @override
  String get tripDelete => 'Elimina viaggio';

  @override
  String get tripShowStops => 'Tappe';

  @override
  String get tripShowMap => 'Mappa';

  @override
  String get tripSectionPlan => 'Programma';

  @override
  String get tripSectionBudget => 'Spese';

  @override
  String get tripSectionDocuments => 'Documenti';

  @override
  String get tripSectionPhotos => 'Foto';

  @override
  String get photosOffTitle => 'Foto non attive';

  @override
  String get photosOffBody =>
      'Questo server non è collegato a Immich: chi lo gestisce può attivarlo seguendo la guida.';

  @override
  String get photosLoadFailed => 'Non riesco a caricare le foto.';

  @override
  String get photosEmptyTitle => 'Ancora nessuna foto';

  @override
  String get photosEmptyBody =>
      'Aggiungi le foto del viaggio: finiscono in un album Immich condiviso con i partecipanti e qui si ordinano per giornata e tappa.';

  @override
  String get photosAdd => 'Aggiungi foto';

  @override
  String photosUploading(int done, int total) {
    return 'Caricamento $done di $total…';
  }

  @override
  String photosUploaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count foto caricate',
      one: '1 foto caricata',
      zero: 'Nessuna foto caricata',
    );
    return '$_temp0';
  }

  @override
  String photosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file superano',
      one: '1 file supera',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sono stati caricati',
      one: 'è stato caricato',
    );
    return '$_temp0 i $mb MB e non $_temp1.';
  }

  @override
  String videosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count video superano',
      one: '1 video supera',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sono stati caricati',
      one: 'è stato caricato',
    );
    return '$_temp0 i $mb MB e non $_temp1.';
  }

  @override
  String get photosOpenImmich => 'Apri in Immich';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count foto',
      one: '1 foto',
    );
    return '$_temp0';
  }

  @override
  String get photosHint =>
      'Con l’app Immich puoi anche aggiungere le foto direttamente all’album condiviso: luogo e ora restano quelli dello scatto.';

  @override
  String get photosElsewhere => 'Durante la giornata';

  @override
  String get photosOutside => 'Fuori dalle date del viaggio';

  @override
  String get photosByDay => 'Per giornata';

  @override
  String get photosByPerson => 'Per persona';

  @override
  String get photosUnknownPerson => 'Altre foto';

  @override
  String get photosDerivedLocation => 'posizione della tappa';

  @override
  String get photosGroupingReadOnly =>
      'Lo sceglie chi può modificare il viaggio';

  @override
  String get photosOpenOriginal => 'Apri l’originale';

  @override
  String get photosPlayVideo => 'Guarda il video';

  @override
  String tripSectionDocumentsCount(int count) {
    return 'Documenti ($count)';
  }

  @override
  String tripSavedToday(String time) {
    return 'Dati delle $time';
  }

  @override
  String tripSavedOn(String date, String time) {
    return 'Dati di $date, $time';
  }

  @override
  String get tripMoreActions => 'Altre azioni';

  @override
  String get tripMenuEdit => 'Modifica nome e date';

  @override
  String get tripMenuLodgings => 'Pernottamenti';

  @override
  String get tripMenuOfflineMap => 'Mappa offline';

  @override
  String get tripMenuExport => 'Esporta';

  @override
  String get tripMenuCopy => 'Duplica';

  @override
  String get copyTripTitle => 'Duplica il viaggio';

  @override
  String get copyTripIntro =>
      'Un nuovo viaggio con le stesse giornate, tappe e pernottamenti, a partire da un’altra data. Partecipanti, spese e documenti non vengono copiati.';

  @override
  String copyTripDefaultName(String name) {
    return 'Copia di $name';
  }

  @override
  String get copyTripStart => 'Data di inizio';

  @override
  String get copyTripStartRequired => 'Scegli da quando inizia la copia.';

  @override
  String get copyTripSubmit => 'Duplica';

  @override
  String copyTripDone(String name) {
    return 'Creato «$name»';
  }

  @override
  String get dayCopy => 'Copia la giornata';

  @override
  String dayNumber(int day) {
    return 'Giorno $day';
  }

  @override
  String get copyDayTitle => 'Copia la giornata';

  @override
  String copyDayIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Le $count tappe vengono aggiunte',
      one: 'La tappa viene aggiunta',
    );
    return '$_temp0 in fondo alla giornata scelta, con le tratte e gli orari fissati.';
  }

  @override
  String get copyDayTrip => 'Viaggio';

  @override
  String get copyDayDay => 'Giornata';

  @override
  String get copyDayAppendHint =>
      'Se la giornata è vuota prende anche titolo, note, ora di partenza e mezzo.';

  @override
  String get copyDayNoTrips =>
      'Non hai viaggi che puoi modificare: duplica il viaggio per averne uno tuo.';

  @override
  String get copyDayLoadFailed =>
      'Non riesco a caricare le giornate di questo viaggio.';

  @override
  String get copyDaySubmit => 'Copia';

  @override
  String copyDayDone(int day) {
    return 'Tappe copiate nel giorno $day';
  }

  @override
  String copyDayDoneOther(int day, String name) {
    return 'Tappe copiate nel giorno $day di «$name»';
  }

  @override
  String get exportTitle => 'Esporta il viaggio';

  @override
  String get exportPdf => 'Programma in PDF';

  @override
  String get exportPdfHint =>
      'Giornate, orari, tratte e pernottamenti, da stampare o tenere sul telefono';

  @override
  String get exportCalendar => 'Calendario (.ics)';

  @override
  String get exportCalendarHint =>
      'Tappe e pernottamenti in Google Calendar, Outlook, Apple Calendar…';

  @override
  String get exportGpx => 'Tracce GPX';

  @override
  String get exportGpxHint =>
      'Percorsi e tappe per OsmAnd, Organic Maps, Komoot…';

  @override
  String get exportNote =>
      'Il file riflette il viaggio di adesso: dopo una modifica va esportato di nuovo.';

  @override
  String get exportOffline => 'Per esportare serve la connessione.';

  @override
  String get exportFailed => 'Non è stato possibile aprire il file esportato.';

  @override
  String get tripReadOnly => 'Sola lettura';

  @override
  String get tripSavedCopyHint =>
      'Copia salvata sul dispositivo: le modifiche degli altri arriveranno al ritorno della rete.';

  @override
  String get tripLodgingsSet => 'Indica dove dormi';

  @override
  String get tripLodgingsManage => 'Gestisci';

  @override
  String get tripLodgingsSeeAll => 'Vedi tutti';

  @override
  String get tripNoStops => 'Nessuna tappa';

  @override
  String get tripMapEmpty =>
      'Le tappe della giornata compariranno qui, con i percorsi tra l’una e l’altra.';

  @override
  String offlineToSendShort(int count) {
    return '$count da inviare';
  }

  @override
  String offlineToSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modifiche da inviare',
      one: '1 modifica da inviare',
    );
    return '$_temp0';
  }

  @override
  String get offlineBarShort => 'Sei offline';

  @override
  String get offlineBar =>
      'Sei offline. Stai usando i dati salvati sul dispositivo; le modifiche ai dettagli di tappe e giornate partono al ritorno della rete.';

  @override
  String get offlineSendingShort => 'Invio delle modifiche…';

  @override
  String get offlineSending => 'Invio delle modifiche fatte offline…';

  @override
  String get offlineServerUnreachable =>
      'Il server non è ancora raggiungibile.';

  @override
  String offlineSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Inviate $count modifiche fatte offline',
      one: 'Inviata la modifica fatta offline',
    );
    return '$_temp0';
  }

  @override
  String offlineRejectedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modifiche fatte offline non sono state applicate',
      one: 'Una modifica fatta offline non è stata applicata',
    );
    return '$_temp0';
  }

  @override
  String offlineOthersSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Le altre $count sono state inviate.',
      one: 'Un’altra è stata inviata.',
    );
    return '$_temp0';
  }

  @override
  String get offlineRejectedHint =>
      'Il viaggio mostra ora i dati aggiornati: puoi rifare le modifiche se servono ancora.';

  @override
  String get commonGotIt => 'Ho capito';

  @override
  String liveInTrip(String name) {
    return '$name è nel viaggio';
  }

  @override
  String liveViewingDay(String name, int day, String date) {
    return '$name sta guardando il giorno $day ($date)';
  }

  @override
  String liveNotConnected(String name) {
    return '$name · non collegato';
  }

  @override
  String get liveReconnecting => 'Riconnessione…';

  @override
  String get liveOffHint =>
      'Le modifiche degli altri compariranno quando la connessione torna. Le tue vengono salvate come sempre.';

  @override
  String get liveOff => 'Aggiornamenti dal vivo non attivi';

  @override
  String get offlineMapInterrupted =>
      'Scaricamento interrotto. Controlla la connessione e riprova.';

  @override
  String get omPreparing => 'Preparazione dello scaricamento…';

  @override
  String get omDownloading => 'Scaricamento della mappa';

  @override
  String omProgress(String done, String total) {
    return '$done di $total';
  }

  @override
  String get omCanClose =>
      'Puoi chiudere questa finestra: lo scaricamento continua.';

  @override
  String get omCancelDownload => 'Annulla scaricamento';

  @override
  String omDownloadedAt(String date, String time) {
    return 'Scaricata $date alle $time';
  }

  @override
  String omOnDevice(String size) {
    return '$size sul dispositivo';
  }

  @override
  String get omStale =>
      'Hai aggiunto luoghi dopo lo scaricamento: aggiorna la mappa per vederli anche senza rete.';

  @override
  String get omCoverage =>
      'Tappe, alloggi e le vie intorno si vedono anche senza rete; il resto della zona con meno dettagli.';

  @override
  String get omUpdate => 'Aggiorna';

  @override
  String get omIntro =>
      'Scarica sul telefono la mappa dei luoghi del viaggio, per consultarla anche senza rete: le vie intorno a tappe e alloggi e, con meno dettagli, il resto della zona.';

  @override
  String get omNoPlaces =>
      'Aggiungi tappe o alloggi per scaricare la mappa della loro zona.';

  @override
  String get omNeedsConnection =>
      'Serve la connessione per scaricare la mappa.';

  @override
  String get omComputing => 'Calcolo della dimensione…';

  @override
  String omSize(String size) {
    return 'Occupa circa $size.';
  }

  @override
  String get omDownload => 'Scarica';

  @override
  String get routeGone => 'Questa tratta non esiste più.';

  @override
  String routeMaxWaypoints(int count) {
    return 'Al massimo $count punti di passaggio per tratta.';
  }

  @override
  String get routeRemovePoint => 'Togli questo punto';

  @override
  String get routeEstimateSuffix => ' (stima)';

  @override
  String get routeTapToAdd =>
      'Tocca la mappa nei punti da cui vuoi passare: il percorso si ricalcola.';

  @override
  String routeTapToEdit(int count) {
    return 'Tocca un punto bianco per toglierlo, o la mappa per aggiungerne un altro (al massimo $count).';
  }

  @override
  String get routeClearAll => 'Togli tutti i punti';

  @override
  String get commonDone => 'Fatto';

  @override
  String routeTitle(String name) {
    return 'Strade per $name';
  }

  @override
  String get addStopTitle => 'Aggiungi tappa';

  @override
  String get addStopUsed => 'Già in questa giornata';

  @override
  String get addStopMine => 'I miei luoghi';

  @override
  String get addStopSearchNew => 'Cerca nuovi';

  @override
  String get addStopFilterHint => 'Filtra per nome o indirizzo';

  @override
  String get addStopSearchHint => 'Es. Colosseo, Trastevere, Via del Corso';

  @override
  String get addStopNoSaved =>
      'Non hai ancora luoghi salvati. Passa a “Cerca nuovi” per trovarne uno su OpenStreetMap.';

  @override
  String get addStopNoMatch =>
      'Nessun luogo salvato corrisponde. Prova con “Cerca nuovi”.';

  @override
  String get addStopTypeMore =>
      'Scrivi almeno due lettere: il luogo scelto viene salvato anche tra i tuoi luoghi.';

  @override
  String get addStopNoResults =>
      'Nessun risultato. Prova con un altro nome o aggiungi la città.';

  @override
  String stopMoved(String name, String date) {
    return '“$name” spostata a $date.';
  }

  @override
  String stopRemoved(String name) {
    return '“$name” rimossa dalla giornata.';
  }

  @override
  String get dayFreeTitle => 'Giornata libera';

  @override
  String get dayFreeBodyEdit =>
      'Aggiungi le tappe dai tuoi luoghi salvati o cercandole su OpenStreetMap: gli orari si calcolano da soli.';

  @override
  String get dayFreeBody => 'Non ci sono ancora tappe in questa giornata.';

  @override
  String dayHeading(int day, String date) {
    return 'Giorno $day, $date';
  }

  @override
  String get dayUntitled => 'Giornata senza titolo';

  @override
  String get dayEdit => 'Modifica giornata';

  @override
  String dayStartsAt(String time) {
    return 'Partenza $time';
  }

  @override
  String dayDefaultMode(String mode) {
    return 'Di base $mode';
  }

  @override
  String dayExpectedEnd(String time) {
    return 'Fine prevista $time';
  }

  @override
  String dayExpectedArrival(String time) {
    return 'Arrivo previsto $time';
  }

  @override
  String nextDaySuffix(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: ' (dopo $days giorni)',
      one: ' (giorno dopo)',
    );
    return '$_temp0';
  }

  @override
  String dayTravelTime(String duration) {
    return '$duration in movimento';
  }

  @override
  String get dayEstimatedSuffix => ' (stimati)';

  @override
  String get dayPartlyEstimatedSuffix => ' (in parte stimati)';

  @override
  String dayLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count orari non rispettati',
      one: '1 orario non rispettato',
    );
    return '$_temp0';
  }

  @override
  String dayClosed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe fuori orario di apertura',
      one: '1 tappa fuori orario di apertura',
    );
    return '$_temp0';
  }

  @override
  String get weatherClear => 'Sereno';

  @override
  String get weatherPartlyCloudy => 'Poco nuvoloso';

  @override
  String get weatherCloudy => 'Nuvoloso';

  @override
  String get weatherFog => 'Nebbia';

  @override
  String get weatherDrizzle => 'Pioviggine';

  @override
  String get weatherRain => 'Pioggia';

  @override
  String get weatherShowers => 'Rovesci';

  @override
  String get weatherSnow => 'Neve';

  @override
  String get weatherThunderstorm => 'Temporale';

  @override
  String weatherRainChance(int percent) {
    return 'pioggia $percent%';
  }

  @override
  String weatherAt(String place) {
    return 'Previsione per $place';
  }

  @override
  String weatherSource(String source) {
    return 'Meteo: $source';
  }

  @override
  String weatherOutdoor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pioggia probabile: valuta di spostare le $count tappe all’aperto',
      one: 'Pioggia probabile: valuta di spostare la tappa all’aperto',
    );
    return '$_temp0';
  }

  @override
  String get dayOptimize => 'Ottimizza l’ordine';

  @override
  String get anchorSuggested => 'Consigliato dai pernottamenti';

  @override
  String get anchorLodging => 'Pernottamento scelto';

  @override
  String get anchorPoint => 'Punto scelto';

  @override
  String get anchorStart => 'Partenza';

  @override
  String get anchorEnd => 'Arrivo';

  @override
  String stopAt(String time) {
    return 'Alle $time';
  }

  @override
  String stopLate(String duration) {
    return 'Arrivo $duration dopo l’orario fissato';
  }

  @override
  String stopWait(String duration) {
    return '$duration liberi prima di questa tappa';
  }

  @override
  String get stopActions => 'Azioni sulla tappa';

  @override
  String get stopEdit => 'Modifica';

  @override
  String get stopMove => 'Sposta in un’altra giornata';

  @override
  String get stopRemove => 'Rimuovi dalla giornata';

  @override
  String get dragToReorder => 'Trascina per riordinare';

  @override
  String openingHoursSuffix(String hours) {
    return ' (orari del giorno: $hours)';
  }

  @override
  String openingBefore(String time) {
    return 'Si arriva prima dell’apertura: apre alle $time';
  }

  @override
  String openingClosesDuring(String time) {
    return 'Chiude alle $time, prima della fine della visita';
  }

  @override
  String get openingAfter => 'Si arriva dopo la chiusura';

  @override
  String get estimateDisabled =>
      'Il calcolo dei percorsi non è attivo sul server: tempo stimato sulla distanza in linea d’aria.';

  @override
  String get estimateUnavailable =>
      'Il servizio dei percorsi non risponde: tempo stimato sulla distanza in linea d’aria. Riapri più tardi per il percorso reale.';

  @override
  String get estimateNoRoute =>
      'Nessun percorso trovato con questo mezzo: tempo stimato sulla distanza in linea d’aria.';

  @override
  String get estimatePending =>
      'Percorso in calcolo: per ora un tempo stimato sulla distanza in linea d’aria.';

  @override
  String get estimate => 'stima';

  @override
  String get legIndicativeTimes => 'Orari indicativi';

  @override
  String legDepartArrive(String departure, String arrival) {
    return 'Partenza $departure, arrivo $arrival';
  }

  @override
  String legUseDayMode(String mode) {
    return 'Usa il mezzo della giornata ($mode)';
  }

  @override
  String get legBeyondCalendar =>
      'Orari indicativi: la data è oltre il calendario pubblicato dall’azienda, si usano le corse dello stesso giorno della settimana.';

  @override
  String get legPickStreets => 'Scegli le strade sulla mappa';

  @override
  String legEditWaypoints(int count) {
    return 'Modifica i punti di passaggio ($count)';
  }

  @override
  String get legRoute => 'Percorso';

  @override
  String get legRoutes => 'Percorsi possibili';

  @override
  String get legHowToGetThere => 'Come arrivare';

  @override
  String legTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cambi',
      one: '1 cambio',
    );
    return '$_temp0';
  }

  @override
  String get legRecommended => 'Percorso consigliato';

  @override
  String legAlternative(int n) {
    return 'Alternativa $n';
  }

  @override
  String stepWalkTo(String place) {
    return 'A piedi fino a $place';
  }

  @override
  String stepTowards(String headsign) {
    return ' verso $headsign';
  }

  @override
  String stepBoardAlight(String from, String to) {
    return 'Sali a $from, scendi a $to';
  }

  @override
  String get stepStop => 'fermata';

  @override
  String get optApplied =>
      'Nuovo ordine applicato: orari e tratte sono stati ricalcolati.';

  @override
  String get optNoStops => 'Questa giornata non ha tappe.';

  @override
  String optIntro(String mode) {
    return 'L’ordine che riduce gli spostamenti $mode, rispettando orari fissi e orari di apertura. Niente cambia finché non lo applichi.';
  }

  @override
  String optStartFrom(String name) {
    return 'Parti da $name';
  }

  @override
  String optArriveAt(String name) {
    return 'Arrivi a $name';
  }

  @override
  String optFinishAt(String name) {
    return 'Finisci a $name';
  }

  @override
  String get optProposed => 'Ordine proposto';

  @override
  String get optCurrent => 'Ordine attuale';

  @override
  String get optEstimated =>
      'Tempi stimati sulla distanza in linea d’aria: il servizio dei percorsi non è disponibile.';

  @override
  String get optKeepCurrent => 'Tieni l’ordine attuale';

  @override
  String get optApply => 'Applica';

  @override
  String get optAlreadyBest => 'L’ordine attuale è già il migliore trovato.';

  @override
  String get optTravelling => 'In movimento';

  @override
  String get optDayEnd => 'Fine della giornata';

  @override
  String optArrivalAt(String name) {
    return 'Arrivo a $name';
  }

  @override
  String get optLate => 'Ritardo sugli orari fissi';

  @override
  String get optClosed => 'Tappe fuori orario di apertura';

  @override
  String optWasNumber(int n) {
    return 'prima era la $nª';
  }

  @override
  String optLateBy(String duration) {
    return '$duration di ritardo';
  }

  @override
  String get optOutsideHours => 'fuori orario di apertura';

  @override
  String lodgingNights(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notti',
      one: '1 notte',
    );
    return '$_temp0, da $from a $to';
  }

  @override
  String get lodgingsIntro =>
      'L’alloggio diventa la partenza consigliata del mattino dopo e l’arrivo della sera, anche nell’ottimizzazione dell’ordine. In ogni giornata puoi scegliere un altro punto.';

  @override
  String get lodgingsNone => 'Nessun pernottamento indicato.';

  @override
  String lodgingsUncovered(String dates) {
    return 'Senza alloggio la notte di $dates';
  }

  @override
  String get lodgingsAdd => 'Aggiungi pernottamento';

  @override
  String get lodgingWhere => 'Dove dormi?';

  @override
  String get lodgingWhereHint => 'Hotel, appartamento, campeggio…';

  @override
  String get lodgingPlaceRequired => 'Scegli dove si trova l’alloggio.';

  @override
  String lodgingRemoved(String name) {
    return '“$name” rimosso dai pernottamenti.';
  }

  @override
  String get lodgingNew => 'Nuovo pernottamento';

  @override
  String get lodgingEdit => 'Modifica pernottamento';

  @override
  String get lodgingPickPlace => 'Scegli il luogo';

  @override
  String get lodgingPickPlaceHint =>
      'Dai tuoi luoghi o cercandolo su OpenStreetMap';

  @override
  String get lodgingTapToChange => 'Tocca per cambiare';

  @override
  String get lodgingFirstNight => 'Prima notte';

  @override
  String get lodgingNightsField => 'Notti';

  @override
  String lodgingCheckout(String date) {
    return 'Partenza $date';
  }

  @override
  String get lodgingNotes => 'Note (prenotazione, orari del check-in…)';

  @override
  String get planClearTime => 'Togli orario';

  @override
  String get dayTitleField => 'Titolo';

  @override
  String get dayTitleHint => 'Es. Roma antica';

  @override
  String get dayStartTime => 'Ora di partenza';

  @override
  String get dayStartTimeHelp => 'Gli orari delle tappe partono da qui.';

  @override
  String get dayModeField => 'Come ci si sposta';

  @override
  String get dayModeHelp => 'Vale per le tratte senza un mezzo scelto.';

  @override
  String get dayStartFrom => 'Si parte da';

  @override
  String get dayEndAt => 'La sera si arriva a';

  @override
  String get fieldNotes => 'Note';

  @override
  String get anchorCustomHint =>
      'Un punto qualsiasi, es. una tappa del viaggio on the road';

  @override
  String get anchorNoLodgings =>
      'Aggiungi i pernottamenti per avere partenza e arrivo consigliati.';

  @override
  String get anchorAutoNone => 'Consigliato (nessun alloggio)';

  @override
  String anchorAuto(String name) {
    return 'Consigliato: $name';
  }

  @override
  String get anchorOther => 'Un altro punto…';

  @override
  String get anchorNone => 'Nessuno: dalla prima all’ultima tappa';

  @override
  String get stopNameRequired => 'Il nome è obbligatorio.';

  @override
  String get stopEditTitle => 'Modifica tappa';

  @override
  String get stopDuration => 'Durata della visita';

  @override
  String get stopFixedTime => 'Orario fisso (facoltativo)';

  @override
  String get stopFixedTimeHelp =>
      'Per visite prenotate o appuntamenti: la tappa non inizia prima di quest’ora.';

  @override
  String get stopArrivalTime => 'Orario di arrivo';

  @override
  String get stopOpeningHours => 'Orari di apertura';

  @override
  String get stopOpeningHoursHelp =>
      'Facoltativi, nel formato OpenStreetMap: es. Mo-Fr 09:00-13:00,15:00-19:00; Sa 10:00-13:00';

  @override
  String get stopNotesHint => 'Biglietti, prenotazioni, cosa non perdere';

  @override
  String get moveTo => 'Sposta in';

  @override
  String dayStopsLower(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe',
      one: '1 tappa',
      zero: 'nessuna tappa',
    );
    return '$_temp0';
  }

  @override
  String docTooLarge(String name) {
    return '“$name” supera 20 MB: caricane una versione più leggera.';
  }

  @override
  String get docUpload => 'Carica documento';

  @override
  String get docEmptyTitle => 'Nessun documento';

  @override
  String get docEmptyBodyEdit =>
      'Carica biglietti, prenotazioni e mappe (PDF, immagini, testo o carte d’imbarco, fino a 20 MB): tutti i partecipanti li avranno a portata di mano.';

  @override
  String get docEmptyBody =>
      'Biglietti e prenotazioni caricati dai partecipanti compariranno qui.';

  @override
  String docCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documenti',
      one: '1 documento',
    );
    return '$_temp0';
  }

  @override
  String docLinkExpense(String name) {
    return 'Spesa: $name';
  }

  @override
  String docLinkLodging(String name) {
    return 'Pernottamento: $name';
  }

  @override
  String docLinkDay(int day, String name) {
    return 'Giorno $day, $name';
  }

  @override
  String docOpenFailed(String name) {
    return 'Non è stato possibile aprire “$name”.';
  }

  @override
  String get docDeleteTitle => 'Eliminare il documento?';

  @override
  String docDeleteBody(String name) {
    return '“$name” verrà eliminato anche per gli altri partecipanti.';
  }

  @override
  String docDeleted(String name) {
    return '“$name” eliminato.';
  }

  @override
  String docMeta(String size, String name, String date) {
    return '$size, caricato da $name $date';
  }

  @override
  String get docActions => 'Azioni sul documento';

  @override
  String get docOpen => 'Apri';

  @override
  String get docDownload => 'Scarica';

  @override
  String get docLinkTo => 'Collega a…';

  @override
  String docUploaded(String name) {
    return '“$name” caricato.';
  }

  @override
  String get docWholeTrip => 'Tutto il viaggio';

  @override
  String get docLinkTitle => 'Collega il documento';

  @override
  String get docLinkedTo => 'Collegato a';

  @override
  String get docLinkedToHelp =>
      'Lo ritrovi accanto alla giornata, alla tappa o alla spesa';

  @override
  String get docUploading => 'Caricamento…';

  @override
  String get docUploadShort => 'Carica';

  @override
  String get expenseAdd => 'Aggiungi spesa';

  @override
  String get expenseEmptyTitle => 'Nessuna spesa registrata';

  @override
  String get expenseEmptyBodyEdit =>
      'Segna alloggi, biglietti e pasti man mano: vedrai quanto costa il viaggio e chi deve dare quanto a chi.';

  @override
  String get expenseEmptyBody =>
      'Quando i partecipanti segneranno le spese, qui troverai il totale e i conti da pareggiare.';

  @override
  String get expenseFab => 'Spesa';

  @override
  String get budgetTotal => 'Spesa totale';

  @override
  String budgetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spese',
      one: '1 spesa',
    );
    return '$_temp0';
  }

  @override
  String budgetPerPerson(String amount) {
    return '$amount a testa';
  }

  @override
  String get budgetByCategory => 'Per categoria';

  @override
  String get budgetBalances => 'Conti tra i partecipanti';

  @override
  String budgetFormerMember(String name) {
    return '$name (non partecipa più)';
  }

  @override
  String budgetPaidShare(String paid, String share) {
    return 'Ha pagato $paid, quota $share';
  }

  @override
  String budgetGave(String amount) {
    return 'ha dato $amount';
  }

  @override
  String budgetReceived(String amount) {
    return 'ha ricevuto $amount';
  }

  @override
  String get budgetEven => 'in pari';

  @override
  String get budgetSettled => 'I conti sono in pari';

  @override
  String get budgetToSettle => 'Per pareggiare';

  @override
  String get budgetNobodyOwes => 'Nessuno deve niente agli altri.';

  @override
  String get budgetGivesTo => ' dà a ';

  @override
  String get expenseSettlement => 'Rimborso';

  @override
  String get budgetClosed => 'Conti chiusi';

  @override
  String get budgetClosedHint =>
      'Tutti i rimborsi sono stati segnati come pagati.';

  @override
  String get budgetReimbursements => 'Rimborsi segnati';

  @override
  String get settleOne => 'Segna come pagato';

  @override
  String get settleAll => 'Segna tutti';

  @override
  String get settleOneTitle => 'Segnare come pagato?';

  @override
  String get settleAllTitle => 'Segnare tutti come pagati?';

  @override
  String settleLine(String from, String amount, String to) {
    return '$from ha dato $amount a $to';
  }

  @override
  String get settleHint =>
      'Il rimborso entra nei saldi (non nel totale speso) e si può annullare.';

  @override
  String get settleConfirm => 'Segna come pagato';

  @override
  String settleDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rimborsi segnati',
      one: 'Rimborso segnato',
    );
    return '$_temp0';
  }

  @override
  String settlementDescription(String from, String to) {
    return 'Rimborso da $from a $to';
  }

  @override
  String get settleUndo => 'Annulla il rimborso';

  @override
  String get settleUndoTitle => 'Annullare il rimborso?';

  @override
  String notifSettlementAdded(String actor, String subject, String amount) {
    return '$actor ha segnato come pagato: $subject ($amount)';
  }

  @override
  String get docWholeTripGroup => 'Tutto il viaggio';

  @override
  String listAnd(String rest, String last) {
    return '$rest e $last';
  }

  @override
  String get expenseSplitAll => 'divisa tra tutti';

  @override
  String expenseSplitOnly(String name) {
    return 'solo per $name';
  }

  @override
  String expenseSplitBetween(String names) {
    return 'divisa tra $names';
  }

  @override
  String expensePaidBy(String name) {
    return 'Pagata da $name';
  }

  @override
  String get formerSuffix => ' (ex)';

  @override
  String get expenseErrDescription => 'Scrivi a cosa si riferisce.';

  @override
  String get expenseErrAmount => 'Importo non valido, es. 12,50.';

  @override
  String get expenseErrRate => 'Indica il cambio.';

  @override
  String get expenseErrPaidBy => 'Chi ha pagato?';

  @override
  String get expenseErrSplit => 'Scegli almeno una persona.';

  @override
  String expenseDeleted(String name) {
    return '“$name” eliminata dalle spese.';
  }

  @override
  String get expenseNew => 'Nuova spesa';

  @override
  String get expenseEdit => 'Modifica spesa';

  @override
  String get expenseDelete => 'Elimina spesa';

  @override
  String get expenseDescription => 'Descrizione';

  @override
  String get expenseDescriptionHint => 'Es. Cena a Trastevere';

  @override
  String get expenseAmount => 'Importo';

  @override
  String get expenseCurrency => 'Valuta';

  @override
  String expenseRate(String from, String to) {
    return 'Cambio: 1 $from in $to';
  }

  @override
  String get expenseRateHelp => 'Il valore del cambio il giorno della spesa';

  @override
  String expenseRateEcb(String date) {
    return 'Cambio BCE del $date';
  }

  @override
  String expenseRateEcbOffline(String date) {
    return 'Ultimo cambio BCE noto, del $date (senza rete)';
  }

  @override
  String expenseRateEcbEquals(String source, String amount) {
    return '$source: pari a $amount';
  }

  @override
  String expenseRateEquals(String amount) {
    return 'Pari a $amount';
  }

  @override
  String get expenseCategory => 'Categoria';

  @override
  String get expensePaidByField => 'Pagata da';

  @override
  String get expenseSplitField => 'Divisa tra';

  @override
  String get expenseEveryone => 'Tutti';

  @override
  String get expenseOnePerson => 'Tutto a carico di una persona';

  @override
  String expenseAboutEach(String amount) {
    return 'Circa $amount a testa';
  }

  @override
  String get expenseDayOptional => 'Giornata (facoltativa)';

  @override
  String get expenseStopOptional => 'Tappa (facoltativa)';

  @override
  String get expenseNoStop => 'Nessuna tappa in particolare';

  @override
  String get openingClosed => 'Chiuso in questo giorno';

  @override
  String get tripAllTrips => 'Tutti i viaggi';

  @override
  String coverageOutside(int count, String regions) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count luoghi del viaggio sono fuori dalle zone coperte',
      one: 'Un luogo del viaggio è fuori dalle zone coperte',
    );
    return '$_temp0 ($regions)';
  }

  @override
  String get coverageRouting => 'lì i tempi di percorso sono stimati.';

  @override
  String get coverageMap =>
      'lì la mappa è meno dettagliata e non si scarica per l’uso offline.';

  @override
  String get coverageBoth =>
      'lì i tempi di percorso sono stimati e la mappa è meno dettagliata.';

  @override
  String coveragePlaces(String places) {
    return 'Fuori zona: $places';
  }

  @override
  String coverageMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'altri $count',
      one: 'un altro',
    );
    return '$_temp0';
  }

  @override
  String get coverageHide => 'Nascondi';

  @override
  String get receiptTake => 'Da scontrino';

  @override
  String get receiptTakeFab => 'Scontrino';

  @override
  String get receiptTakeFailed =>
      'Non è stato possibile scattare la foto: inserisci la spesa a mano.';

  @override
  String get receiptPhoto => 'Foto dello scontrino';

  @override
  String get receiptAttach => 'Allega la foto alla spesa';

  @override
  String receiptUploadLabel(String name) {
    return 'Foto dello scontrino “$name”';
  }

  @override
  String get splitModeEqual => 'Parti uguali';

  @override
  String get splitModeShares => 'Quote';

  @override
  String get splitModeAmounts => 'Importi';

  @override
  String expenseSplitByShares(String split) {
    return '$split, per quote';
  }

  @override
  String expenseSplitByAmounts(String split) {
    return '$split, per importi';
  }

  @override
  String expenseSharesSuffix(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'quote',
      one: 'quota',
    );
    return '$_temp0';
  }

  @override
  String get expenseErrShares =>
      'Indica per ogni persona una quota maggiore di zero (es. 1, 2 o 0,5).';

  @override
  String get expenseErrAmounts =>
      'Gli importi delle persone devono fare il totale della spesa.';

  @override
  String get expenseAmountsOk => 'Gli importi fanno il totale.';

  @override
  String expenseAmountsLeft(String amount) {
    return 'Mancano $amount per arrivare al totale.';
  }

  @override
  String expenseAmountsOver(String amount) {
    return 'Gli importi superano il totale di $amount.';
  }

  @override
  String photosQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count foto in coda: partiranno appena torna la rete.',
      one: '1 foto in coda: partirà appena torna la rete.',
    );
    return '$_temp0';
  }

  @override
  String photosPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count foto in attesa di invio',
      one: '1 foto in attesa di invio',
    );
    return '$_temp0';
  }

  @override
  String get photosSendNow => 'Invia ora';

  @override
  String photoUploadLabel(String name) {
    return 'Foto “$name”';
  }

  @override
  String get photosGrid => 'Elenco';

  @override
  String get photosMap => 'Mappa';

  @override
  String photosWithoutPosition(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count foto senza posizione non sono sulla mappa.',
      one: '1 foto senza posizione non è sulla mappa.',
    );
    return '$_temp0';
  }

  @override
  String get tripSectionLists => 'Liste';

  @override
  String get checklistTodo => 'Da fare';

  @override
  String get checklistPacking => 'Bagagli';

  @override
  String checklistProgress(int done, int total) {
    return '$done di $total';
  }

  @override
  String get checklistAddTodo => 'Aggiungi una cosa da fare';

  @override
  String get checklistAddPacking => 'Aggiungi qualcosa da portare';

  @override
  String get checklistMoreDetails => 'Altri dettagli';

  @override
  String get checklistEmptyTodo =>
      'Prenotazioni, biglietti, assicurazione: scrivi qui cosa c’è da fare e dividetevi i compiti.';

  @override
  String get checklistEmptyPacking =>
      'Ancora niente in valigia. Una voce “per ognuno”, come il documento d’identità, la spunta ciascuno per sé.';

  @override
  String get checklistEmptyReadOnly => 'La lista è ancora vuota.';

  @override
  String get checklistPerPerson => 'Per ognuno';

  @override
  String get checklistPerPersonHint =>
      'Ognuno la spunta per sé, come il documento d’identità.';

  @override
  String checklistPerPersonCount(int done, int total) {
    return 'Per ognuno: $done di $total';
  }

  @override
  String checklistAssignee(String name) {
    return 'Se ne occupa $name';
  }

  @override
  String checklistDue(String date) {
    return 'Entro $date';
  }

  @override
  String checklistDoneBy(String name) {
    return 'Fatto da $name';
  }

  @override
  String get checklistNew => 'Nuova voce';

  @override
  String get checklistEdit => 'Modifica voce';

  @override
  String get checklistText => 'Voce';

  @override
  String get checklistAssigneeLabel => 'Chi se ne occupa';

  @override
  String get checklistNobody => 'Nessuno in particolare';

  @override
  String get checklistDueLabel => 'Scadenza';

  @override
  String get checklistNoDue => 'Nessuna scadenza';

  @override
  String get checklistDelete => 'Elimina voce';

  @override
  String checklistDeleted(String name) {
    return '“$name” eliminata dalle liste';
  }

  @override
  String get checklistErrText => 'Scrivi la voce.';

  @override
  String offlineNewChecklistItem(String name) {
    return 'Nuova voce “$name”';
  }

  @override
  String offlineEditChecklistItem(String name) {
    return 'Modifica della voce “$name”';
  }

  @override
  String offlineDeleteChecklistItem(String name) {
    return 'Eliminazione della voce “$name”';
  }

  @override
  String offlineCheckItem(String name) {
    return 'Spunta di “$name”';
  }

  @override
  String offlineUncheckItem(String name) {
    return 'Spunta tolta da “$name”';
  }

  @override
  String get offlineReorderChecklist => 'Nuovo ordine della lista';

  @override
  String notifChecklistAssigned(String actor, String subject) {
    return '$actor ti ha affidato “$subject”';
  }

  @override
  String get budgetPlanTitle => 'Budget previsto';

  @override
  String get budgetPlanSet => 'Fissa un budget';

  @override
  String get budgetPlanEdit => 'Modifica il budget';

  @override
  String get budgetPlanHelp =>
      'Quanto pensate di spendere, deciso insieme prima di partire. Si confronta con le spese man mano che arrivano.';

  @override
  String get budgetPlanForGroup => 'Per il gruppo';

  @override
  String get budgetPlanForPerson => 'A persona';

  @override
  String get budgetPlanTotal => 'Totale';

  @override
  String get budgetPlanByCategory => 'Per categoria';

  @override
  String get budgetPlanByCategoryHelp =>
      'Facoltativo. Senza totale, il budget è la somma delle categorie.';

  @override
  String get budgetPlanRemove => 'Togli il budget';

  @override
  String get budgetPlanErrAmount =>
      'Gli importi devono essere maggiori di zero, con al massimo due decimali.';

  @override
  String get budgetPlanErrEmpty => 'Indica il totale o almeno una categoria.';

  @override
  String get budgetPlanGroupNote => 'Per il gruppo';

  @override
  String budgetPlanPerPersonNote(String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone',
      one: '1 persona',
    );
    return '$amount a persona, $_temp0';
  }

  @override
  String budgetPlanGroupEquivalent(String amount, int count) {
    return '$amount per il gruppo ($count persone)';
  }

  @override
  String budgetPlanPersonEquivalent(String amount) {
    return '$amount a persona';
  }

  @override
  String budgetPlanSpentOf(String spent, String planned) {
    return 'Speso $spent di $planned';
  }

  @override
  String budgetPlanLeft(String amount) {
    return 'Restano $amount';
  }

  @override
  String budgetPlanOver(String amount) {
    return 'Sforato di $amount';
  }

  @override
  String budgetPlanForecast(String amount) {
    return 'A questo ritmo, $amount a fine viaggio';
  }

  @override
  String get offlineEditBudget => 'Modifica del budget';

  @override
  String notifBudgetAlmostReached(String amount) {
    return 'Le spese hanno superato il 90% del budget ($amount)';
  }

  @override
  String notifBudgetExceeded(String amount) {
    return 'Le spese hanno superato il budget ($amount)';
  }

  @override
  String get tripSectionProposals => 'Proposte';

  @override
  String get proposalsIntro =>
      'Chiedete al gruppo e decidete insieme: ognuno vota e la scelta può diventare una tappa.';

  @override
  String get proposalsNew => 'Nuova proposta';

  @override
  String get proposalsEmptyTitle => 'Nessuna proposta';

  @override
  String get proposalsEmptyBody =>
      'Proponi dove cenare, cosa visitare o come muovervi: gli altri votano e la scelta può diventare una tappa.';

  @override
  String get proposalsOpen => 'Da votare';

  @override
  String get proposalsClosed => 'Decise';

  @override
  String proposalBy(String name) {
    return 'Proposta da $name';
  }

  @override
  String proposalDeadline(String date) {
    return 'Si vota fino al $date';
  }

  @override
  String get proposalExpired => 'Scaduta: da chiudere';

  @override
  String get proposalMultiple => 'Più scelte';

  @override
  String proposalVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voti',
      one: '1 voto',
      zero: 'nessun voto',
    );
    return '$_temp0';
  }

  @override
  String proposalVoters(int voters, int members) {
    return 'Hanno votato in $voters su $members';
  }

  @override
  String get proposalAddOption => 'Aggiungi un’opzione';

  @override
  String get proposalClose => 'Chiudi';

  @override
  String get proposalCloseTitle => 'Chiudi la proposta';

  @override
  String get proposalCloseHint =>
      'Scegli l’opzione decisa: gli altri ricevono una notifica.';

  @override
  String get proposalTie => 'Parità: scegli tu tra le più votate.';

  @override
  String get proposalReopen => 'Riapri';

  @override
  String get proposalEdit => 'Modifica';

  @override
  String get proposalDelete => 'Elimina';

  @override
  String get proposalMoreActions => 'Altre azioni';

  @override
  String proposalDeleted(String question) {
    return 'Proposta eliminata: “$question”';
  }

  @override
  String proposalDecidedBy(String name) {
    return 'Decisa da $name';
  }

  @override
  String get proposalDecided => 'Decisa';

  @override
  String get proposalAddStop => 'Aggiungi come tappa';

  @override
  String get proposalStopInPlan => 'Nel programma';

  @override
  String proposalStopAdded(String name, String day) {
    return '“$name” aggiunta al $day';
  }

  @override
  String get proposalPickDay => 'In quale giornata?';

  @override
  String get proposalRemoveOption => 'Togli l’opzione';

  @override
  String get proposalEditTitle => 'Modifica la proposta';

  @override
  String get proposalQuestion => 'Domanda';

  @override
  String get proposalQuestionHint => 'Es. Dove ceniamo sabato?';

  @override
  String get proposalDay => 'Giornata';

  @override
  String get proposalNoDay => 'Nessuna in particolare';

  @override
  String get proposalDeadlineLabel => 'Si vota fino al';

  @override
  String get proposalNoDeadline => 'Nessuna scadenza';

  @override
  String get proposalMultipleLabel => 'Si possono votare più opzioni';

  @override
  String get proposalOptions => 'Opzioni';

  @override
  String proposalOptionHint(int n) {
    return 'Opzione $n';
  }

  @override
  String get proposalPickPlace => 'Scegli un luogo';

  @override
  String get proposalErrQuestion => 'Scrivi la domanda.';

  @override
  String get proposalErrOptions => 'Servono almeno due opzioni.';

  @override
  String get proposalOptionText => 'Opzione';

  @override
  String get proposalOptionNote => 'Nota (facoltativa)';

  @override
  String proposalsBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proposte da votare per questa giornata',
      one: '1 proposta da votare per questa giornata',
    );
    return '$_temp0';
  }

  @override
  String get proposalsBannerAction => 'Vota';

  @override
  String notifProposalAdded(String actor, String subject) {
    return '$actor propone: “$subject”';
  }

  @override
  String notifProposalClosed(String actor, String subject, String detail) {
    return '$actor ha chiuso “$subject”: $detail';
  }

  @override
  String offlineNewProposal(String question) {
    return 'Nuova proposta “$question”';
  }

  @override
  String offlineEditProposal(String question) {
    return 'Modifica della proposta “$question”';
  }

  @override
  String offlineDeleteProposal(String question) {
    return 'Eliminazione della proposta “$question”';
  }

  @override
  String offlineAddOption(String name) {
    return 'Nuova opzione “$name”';
  }

  @override
  String offlineDeleteOption(String name) {
    return 'Eliminazione dell’opzione “$name”';
  }

  @override
  String offlineVote(String question) {
    return 'Voto su “$question”';
  }

  @override
  String offlineCloseProposal(String question) {
    return 'Chiusura della proposta “$question”';
  }

  @override
  String offlineReopenProposal(String question) {
    return 'Riapertura della proposta “$question”';
  }

  @override
  String get linkCopy => 'Copia il link';

  @override
  String get linkShare => 'Condividi';

  @override
  String get linkCopied => 'Link copiato.';

  @override
  String get linkRegenerate => 'Nuovo link';

  @override
  String get linkRegenerateHint => 'Il link di prima smetterà di funzionare.';

  @override
  String get linkRevoke => 'Ritira il link';

  @override
  String get linkRevoked => 'Link ritirato.';

  @override
  String reminderDayTitle(int minutes) {
    return 'Tra $minutes min si parte';
  }

  @override
  String reminderDayBody(String day, String time) {
    return '$day: partenza alle $time';
  }

  @override
  String reminderDayBodyFrom(String day, String time, String place) {
    return '$day: partenza alle $time da $place';
  }

  @override
  String reminderStopTitle(int minutes, String stop) {
    return 'Tra $minutes min si parte per $stop';
  }

  @override
  String reminderStopBody(String time, String duration, String mode) {
    return 'Arrivo alle $time, $duration $mode';
  }

  @override
  String get channelGroupName => 'Notifiche del gruppo';

  @override
  String get channelGroupDescription =>
      'Modifiche, spese e proposte dei compagni di viaggio';

  @override
  String get channelRemindersName => 'Promemoria di tappe e spostamenti';

  @override
  String get channelRemindersDescription =>
      'Prima della partenza delle giornate, delle tappe a orario fisso e negli spostamenti';

  @override
  String get deviceSection => 'Notifiche sul telefono';

  @override
  String get deviceGroupTitle => 'Notifiche del gruppo';

  @override
  String get deviceGroupBody =>
      'Modifiche, spese e proposte dei compagni di viaggio, appena succedono, anche con l’app chiusa.';

  @override
  String get deviceSectionBrowser => 'Notifiche nel browser';

  @override
  String get browserGroupBody =>
      'Modifiche, spese e proposte dei compagni di viaggio, appena succedono, anche con la scheda chiusa (finché il browser è aperto).';

  @override
  String get pushUnavailable =>
      'Non attive su questo server: le notifiche restano nell’elenco dell’app.';

  @override
  String get pushRefused =>
      'Il browser non permette a questo sito di mostrare notifiche: si consentono dalle impostazioni del sito.';

  @override
  String get deviceRemindersTitle => 'Promemoria di tappe e spostamenti';

  @override
  String get deviceRemindersBody =>
      'Prima della partenza di ogni giornata, prima di mettersi in strada verso le tappe a orario fisso e negli spostamenti (quando uscire, navetta, imbarco, check-in), nei prossimi 7 giorni.';

  @override
  String get deviceLead => 'Anticipo';

  @override
  String deviceLeadMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get devicePermissionDenied =>
      'Android non permette all’app di mostrare notifiche.';

  @override
  String get devicePermissionAllow => 'Consenti';

  @override
  String get deviceExactDenied =>
      'Senza il permesso per gli orari precisi i promemoria possono arrivare con qualche minuto di ritardo.';

  @override
  String get deviceExactAllow => 'Orari precisi';

  @override
  String get tripSectionToday => 'Oggi';

  @override
  String get tripsInProgress => 'In corso';

  @override
  String todayHeading(String date) {
    return 'Oggi, $date';
  }

  @override
  String get todayNotInProgressTitle => 'Il viaggio non è in corso';

  @override
  String get todayNotInProgressBody =>
      'Questa vista serve durante il viaggio, nelle sue date.';

  @override
  String get todayFreeTitle => 'Giornata libera';

  @override
  String get todayFreeBody => 'Oggi non ci sono tappe in programma.';

  @override
  String get todayFinishedTitle => 'Tappe di oggi finite';

  @override
  String todayFinishedBody(String name) {
    return 'L’ultima era $name.';
  }

  @override
  String get todayYouAreAt => 'Siete qui';

  @override
  String todayUntil(String time) {
    return 'fino alle $time';
  }

  @override
  String get todayFirstStop => 'Prima tappa';

  @override
  String get todayNextStop => 'Prossima tappa';

  @override
  String todayLeaveAt(String time) {
    return 'Partite alle $time';
  }

  @override
  String todayArriveAt(String time) {
    return 'arrivo alle $time';
  }

  @override
  String todayLeaveIn(String duration) {
    return 'tra $duration';
  }

  @override
  String get todayLeaveNowHint => 'è ora di partire';

  @override
  String todayLeaveLate(String duration) {
    return 'già $duration di ritardo';
  }

  @override
  String get todayNavigate => 'Naviga';

  @override
  String get todayLeavingNow => 'Partiamo adesso';

  @override
  String get todayLate => 'Siamo in ritardo';

  @override
  String todayLateBy(int minutes) {
    return '+$minutes min';
  }

  @override
  String get todayLateOther => 'Altro…';

  @override
  String get todayLateDialogTitle => 'Di quanto siete in ritardo?';

  @override
  String get todayLateDialogLabel => 'Minuti di ritardo';

  @override
  String get todayOnTime => 'Siamo in orario';

  @override
  String get todayDelayUpdated => 'Orari aggiornati per tutto il gruppo.';

  @override
  String get todayRest => 'La giornata';

  @override
  String get todayOpenPlan => 'Programma';

  @override
  String todayBackAt(String place, String time) {
    return 'Rientro a $place alle $time';
  }

  @override
  String delayLate(String duration) {
    return 'In ritardo di $duration';
  }

  @override
  String delayEarly(String duration) {
    return 'In anticipo di $duration';
  }

  @override
  String delayHint(String stop) {
    return 'Orari spostati per tutto il gruppo da $stop in poi.';
  }

  @override
  String get navigateFailed => 'Non c’è un’app per le indicazioni.';

  @override
  String offlineDelaySet(String duration) {
    return 'Ritardo di $duration';
  }

  @override
  String get offlineDelayCleared => 'In orario';

  @override
  String get historyTitle => 'Cronologia';

  @override
  String get historyAll => 'Modifiche';

  @override
  String get historyDeletedStops => 'Tappe eliminate';

  @override
  String get historyYou => 'Tu';

  @override
  String historyBy(String who, String time) {
    return '$who, $time';
  }

  @override
  String historyWithSubject(String label, String subject) {
    return '$label: $subject';
  }

  @override
  String get historyEmpty =>
      'Ancora nessuna modifica: qui si vede chi cambia il viaggio, che cosa e quando.';

  @override
  String get historyDeletedIntro =>
      'Una tappa eliminata si recupera per 30 giorni, con voti, spese, documenti e foto.';

  @override
  String get historyDeletedEmpty =>
      'Nessuna tappa eliminata negli ultimi 30 giorni.';

  @override
  String get historyRestore => 'Recupera';

  @override
  String get historyRestoreWhere => 'In quale giornata?';

  @override
  String get historyRestoreOffline =>
      'Per recuperare una tappa serve la connessione.';

  @override
  String get historyDayGone => 'La sua giornata non c’è più';

  @override
  String historyDeletedBy(String who, String when) {
    return 'Eliminata da $who, $when';
  }

  @override
  String historyDeletedByYou(String when) {
    return 'Eliminata da te, $when';
  }

  @override
  String historyDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Si recupera ancora per $days giorni',
      one: 'Si recupera ancora per un giorno',
    );
    return '$_temp0';
  }

  @override
  String stopRestored(String name) {
    return '“$name” è di nuovo nel programma.';
  }

  @override
  String get commonUndo => 'Annulla';

  @override
  String get historyTrip => 'Dati del viaggio modificati';

  @override
  String get historyJourneyDefaults => 'Anticipi degli spostamenti modificati';

  @override
  String get historyOther => 'Viaggio modificato';

  @override
  String historyMember(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Partecipante aggiunto',
      'deleted': 'Partecipante tolto',
      'left': 'Uscita dal viaggio',
      'other': 'Ruolo cambiato',
    });
    return '$_temp0';
  }

  @override
  String historyProposal(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Proposta aggiunta',
      'deleted': 'Proposta eliminata',
      'other': 'Proposta modificata',
    });
    return '$_temp0';
  }

  @override
  String historyDay(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'reordered': 'Ordine delle tappe cambiato',
      'swapped': 'Giornate scambiate',
      'other': 'Giornata modificata',
    });
    return '$_temp0';
  }

  @override
  String historyStop(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Tappa aggiunta',
      'deleted': 'Tappa eliminata',
      'restored': 'Tappa recuperata',
      'moved': 'Tappa spostata in un’altra giornata',
      'other': 'Tappa modificata',
    });
    return '$_temp0';
  }

  @override
  String historyLodging(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Pernottamento aggiunto',
      'deleted': 'Pernottamento eliminato',
      'other': 'Pernottamento modificato',
    });
    return '$_temp0';
  }

  @override
  String historyJourney(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Spostamento aggiunto',
      'deleted': 'Spostamento eliminato',
      'other': 'Spostamento modificato',
    });
    return '$_temp0';
  }

  @override
  String historyExpense(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Spesa aggiunta',
      'deleted': 'Spesa eliminata',
      'other': 'Spesa modificata',
    });
    return '$_temp0';
  }

  @override
  String historyAttachment(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Documento aggiunto',
      'deleted': 'Documento eliminato',
      'other': 'Documento modificato',
    });
    return '$_temp0';
  }

  @override
  String historyChecklist(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Voce aggiunta alle liste',
      'deleted': 'Voce tolta dalle liste',
      'other': 'Voce delle liste modificata',
    });
    return '$_temp0';
  }

  @override
  String historyChecklistMany(int count, String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': '$count voci aggiunte alle liste',
      'other': '$count voci delle liste modificate',
    });
    return '$_temp0';
  }

  @override
  String historyBudget(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'deleted': 'Budget previsto tolto',
      'other': 'Budget previsto modificato',
    });
    return '$_temp0';
  }

  @override
  String get tripMenuTransfers => 'Spostamenti';

  @override
  String get transfersIntro =>
      'Spostamenti porta a porta: dall’alloggio (o da casa) all’arrivo, con taxi, voli, treni, auto e parcheggi. Nel programma ogni spostamento sta tra le tappe della sua giornata.';

  @override
  String get transfersNone => 'Ancora nessuno spostamento';

  @override
  String get transfersAdd => 'Aggiungi spostamento';

  @override
  String get transferNew => 'Nuovo spostamento';

  @override
  String get transferEdit => 'Modifica spostamento';

  @override
  String get transferFrom => 'Partenza da';

  @override
  String get transferTo => 'Arrivo a';

  @override
  String get transferPickPlace => 'Scegli il luogo';

  @override
  String get transferPickPlaceHint => 'Stazione, aeroporto, porto…';

  @override
  String get transferWhereFrom => 'Da dove si parte?';

  @override
  String get transferWhereTo => 'Dove si arriva?';

  @override
  String get transferDepartureDay => 'Giorno di partenza';

  @override
  String get transferDepartureTime => 'Ora di partenza';

  @override
  String get transferArrivalDay => 'Giorno di arrivo';

  @override
  String get transferArrivalTime => 'Ora di arrivo';

  @override
  String get transferLocalTimes =>
      'Orari locali di ciascun luogo, come sul biglietto: il fuso si ricava dalla posizione.';

  @override
  String get transferCarrier => 'Compagnia';

  @override
  String get transferNumber => 'Numero';

  @override
  String get transferBookingCode => 'Codice di prenotazione';

  @override
  String get transferSeats => 'Posti';

  @override
  String get transferNotes => 'Note';

  @override
  String get transferPassengers => 'Chi viaggia';

  @override
  String get transferPlacesRequired =>
      'Scegli da dove si parte e dove si arriva.';

  @override
  String transferRemoved(String name) {
    return '“$name” rimosso dagli spostamenti.';
  }

  @override
  String transferRoute(String from, String to) {
    return '$from – $to';
  }

  @override
  String transferWhen(String date, String departure, String arrival) {
    return '$date, $departure – $arrival';
  }

  @override
  String get transferLocalTime => 'orari locali';

  @override
  String transferArrivesAt(String time) {
    return 'Arrivo alle $time';
  }

  @override
  String get transferDepartureLabel => 'Si parte';

  @override
  String get transferArrivalLabel => 'Si arriva';

  @override
  String transferBeThereBy(String time) {
    return 'Essere lì entro le $time';
  }

  @override
  String transferLate(String duration) {
    return 'Si arriva $duration dopo l’ora consigliata per lo spostamento';
  }

  @override
  String transferBooking(String code) {
    return 'Prenotazione $code';
  }

  @override
  String transferSeatsValue(String seats) {
    return 'Posti $seats';
  }

  @override
  String transferTravellers(String names) {
    return 'Viaggiano: $names';
  }

  @override
  String dayStartsAfterArrival(String time) {
    return 'Si comincia alle $time, dopo l’arrivo';
  }

  @override
  String get anchorTransfer => 'Arrivo dello spostamento';

  @override
  String docLinkTransfer(String name) {
    return 'Tratta: $name';
  }

  @override
  String offlineEditTransfer(String from, String to) {
    return 'Spostamento $from – $to modificato';
  }

  @override
  String get todayTransfers => 'Spostamenti di oggi';

  @override
  String todayTransferDirections(String place) {
    return 'Indicazioni per $place';
  }

  @override
  String get placesImport => 'Importa luoghi';

  @override
  String get placesImportFromFile => 'Importa da un file';

  @override
  String get placesImportOffline =>
      'Serve la connessione per importare i luoghi.';

  @override
  String get placesImportReading => 'Lettura del file…';

  @override
  String placesImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count luoghi nel file',
      one: '1 luogo nel file',
    );
    return '$_temp0';
  }

  @override
  String placesImportSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementi ignorati: senza nome o non sono punti.',
      one: '1 elemento ignorato: senza nome o non è un punto.',
    );
    return '$_temp0';
  }

  @override
  String get placesImportGeocodingUnavailable =>
      'La ricerca dei luoghi non risponde: quelli senza posizione non si possono importare adesso.';

  @override
  String get placesImportGeocodingLimit =>
      'Solo i primi 50 luoghi senza posizione sono stati cercati per nome.';

  @override
  String get placesImportToCheckHint =>
      '\"Da controllare\": posizione trovata cercando il nome, verificala dopo l’importazione.';

  @override
  String get placesImportStatusNew => 'Nuovo';

  @override
  String get placesImportStatusSaved => 'Già salvato';

  @override
  String get placesImportStatusRepeated => 'Ripetuto nel file';

  @override
  String get placesImportStatusToCheck => 'Da controllare';

  @override
  String get placesImportStatusNoLocation => 'Senza posizione';

  @override
  String get placesImportCollection => 'Collezione';

  @override
  String get placesImportNewCollection => 'Nuova collezione';

  @override
  String get placesImportCollectionName => 'Nome della nuova collezione';

  @override
  String get placesImportTags => 'Tag da aggiungere (separati da virgole)';

  @override
  String get placesImportGroupsHint => 'Le cartelle del file diventano tag.';

  @override
  String get placesImportAll => 'Tutti';

  @override
  String get placesImportNone => 'Nessuno';

  @override
  String placesImportButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Importa $count luoghi',
      one: 'Importa 1 luogo',
      zero: 'Importa',
    );
    return '$_temp0';
  }

  @override
  String placesImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count luoghi importati.',
      one: '1 luogo importato.',
    );
    return '$_temp0';
  }

  @override
  String get stopVisited => 'Ci siamo stati';

  @override
  String get stopVisitedUndo => 'Togli “ci siamo stati”';

  @override
  String get stopVisitedHint => 'La spunta vale per tutto il gruppo.';

  @override
  String stopVisitedBy(String name, String when) {
    return 'Segnato da $name, $when';
  }

  @override
  String get stopVisitedViewer =>
      'Chi modifica il viaggio segna le tappe in cui siete stati.';

  @override
  String get stopReviews => 'Voti e commenti';

  @override
  String get reviewYours => 'Il tuo voto';

  @override
  String reviewStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stelle',
      one: '1 stella',
    );
    return '$_temp0';
  }

  @override
  String get reviewComment => 'Una frase (facoltativa)';

  @override
  String get reviewRemove => 'Togli il voto';

  @override
  String get reviewGroup => 'Voti del gruppo';

  @override
  String get reviewNone => 'Nessuno ha ancora votato questa tappa.';

  @override
  String get reviewErrRating => 'Scegli da 1 a 5 stelle.';

  @override
  String get reviewSaved => 'Voto salvato';

  @override
  String ratingSummary(String average, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voti',
      one: '1 voto',
    );
    return '$average su 5 · $_temp0';
  }

  @override
  String get diaryTitle => 'Diario';

  @override
  String get diaryWrite => 'Scrivi nel diario';

  @override
  String get diaryEmpty => 'Ancora niente: com’è andata?';

  @override
  String get diaryNew => 'Nuova voce del diario';

  @override
  String get diaryEdit => 'Modifica la voce';

  @override
  String get diaryText => 'Com’è andata?';

  @override
  String get diaryDelete => 'Elimina la voce';

  @override
  String get diaryDeleted => 'Voce del diario eliminata';

  @override
  String get diaryErrText => 'Scrivi qualcosa.';

  @override
  String get diaryEdited => 'modificata';

  @override
  String get diaryEntryActions => 'Azioni sulla voce';

  @override
  String placeVisitedIn(String when, String trip) {
    return 'Ci siete stati: $when, $trip';
  }

  @override
  String placeVisitedMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: ' e altri $count viaggi',
      one: ' e un altro viaggio',
    );
    return '$_temp0';
  }

  @override
  String notifDiaryAdded(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ha scritto $count voci nel diario',
      one: 'ha scritto nel diario',
    );
    return '$actor $_temp0';
  }

  @override
  String offlineVisitStop(String name) {
    return '“$name”: ci siamo stati';
  }

  @override
  String offlineUnvisitStop(String name) {
    return '“$name”: spunta tolta';
  }

  @override
  String offlineReviewStop(String name) {
    return 'Voto a “$name”';
  }

  @override
  String offlineDeleteReview(String name) {
    return 'Voto tolto da “$name”';
  }

  @override
  String get offlineNewDiaryEntry => 'Nuova voce del diario';

  @override
  String get offlineEditDiaryEntry => 'Voce del diario modificata';

  @override
  String get offlineDeleteDiaryEntry => 'Voce del diario eliminata';

  @override
  String get widgetSignedOut => 'Accedi per vedere i tuoi viaggi';

  @override
  String get widgetOpenApp => 'Tocca per aprire l’app';

  @override
  String get widgetNextTrip => 'Prossimo viaggio';

  @override
  String get widgetTomorrow => 'domani';

  @override
  String widgetInDays(int days) {
    return 'tra $days giorni';
  }

  @override
  String get widgetNoTrips => 'Nessun viaggio in programma';

  @override
  String widgetThen(String name) {
    return 'Poi $name';
  }

  @override
  String get widgetTimeDeparts => 'parte';

  @override
  String get widgetTimeUntil => 'fino alle';

  @override
  String get widgetTimeLeave => 'partenza';

  @override
  String get widgetTimeArrive => 'arrivo';

  @override
  String get nearbyTitle => 'Qui vicino';

  @override
  String nearbyAround(String name) {
    return 'Intorno a $name';
  }

  @override
  String nearbyAroundAt(String name, String date, String time) {
    return 'Intorno a $name, $date alle $time';
  }

  @override
  String get nearbyMyPosition => 'La mia posizione';

  @override
  String get nearbyMyPositionNow => 'Intorno a te, adesso';

  @override
  String get nearbyLocating => 'Cerco la tua posizione…';

  @override
  String get nearbyLocationDenied =>
      'Senza il permesso della posizione si può cercare solo intorno alle tappe e ai pernottamenti.';

  @override
  String get nearbyLocationOff => 'La posizione del dispositivo è spenta.';

  @override
  String get nearbyLocationFailed => 'Non riesco a trovare la tua posizione.';

  @override
  String get nearbyLocationNote =>
      'La posizione si legge una volta sola per questa ricerca: non viene salvata né condivisa.';

  @override
  String get nearbyOnlyOpen => 'Solo aperti';

  @override
  String get nearbyOffline =>
      'Sei offline: la ricerca dei luoghi vicini richiede la connessione.';

  @override
  String nearbyNone(String distance) {
    return 'Niente di questo tipo entro $distance.';
  }

  @override
  String get nearbyNoneOpen =>
      'Nessun luogo risulta aperto: gli orari si conoscono solo per alcuni luoghi. Prova senza il filtro.';

  @override
  String nearbyWalk(String distance, String minutes) {
    return '$distance · $minutes min a piedi';
  }

  @override
  String get nearbyOpen => 'Aperto';

  @override
  String nearbyOpenUntil(String time) {
    return 'Aperto fino alle $time';
  }

  @override
  String nearbyOpensAt(String time) {
    return 'Apre alle $time';
  }

  @override
  String get nearbyClosed => 'Chiuso';

  @override
  String get nearbyClosedToday => 'Chiuso tutto il giorno';

  @override
  String get nearbyHoursUnknown => 'Orari non noti';

  @override
  String get nearbyAddStop => 'Aggiungi come tappa';

  @override
  String nearbyAddStopAfter(String name) {
    return 'Aggiungi dopo “$name”';
  }

  @override
  String get nearbySave => 'Salva nei luoghi';

  @override
  String nearbySaved(String name) {
    return '“$name” salvato nei luoghi.';
  }

  @override
  String nearbyStopAdded(String name) {
    return '“$name” aggiunto alla giornata.';
  }

  @override
  String get nearbyMore => 'Altre azioni';

  @override
  String get nearbyCatRestaurants => 'Ristoranti';

  @override
  String get nearbyCatCafes => 'Bar e caffè';

  @override
  String get nearbyCatIceCream => 'Gelaterie';

  @override
  String get nearbyCatSupermarkets => 'Supermercati';

  @override
  String get nearbyCatPharmacies => 'Farmacie';

  @override
  String get nearbyCatToilets => 'Bagni pubblici';

  @override
  String get nearbyCatAtms => 'Bancomat';

  @override
  String get nearbyCatTransit => 'Fermate dei mezzi';

  @override
  String get nearbyCatParking => 'Parcheggi';

  @override
  String get nearbyCatSights => 'Musei e attrazioni';

  @override
  String get nearbyUnnamedToilet => 'Bagno pubblico';

  @override
  String get nearbyUnnamedAtm => 'Bancomat';

  @override
  String get nearbyUnnamedParking => 'Parcheggio';

  @override
  String get nearbyUnnamed => 'Senza nome';

  @override
  String weatherRainFrom(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pioggia dalle $time su $count tappe all’aperto',
      one: 'Pioggia dalle $time sulla tappa all’aperto',
    );
    return '$_temp0';
  }

  @override
  String stopRain(int percent, String time) {
    return 'Pioggia $percent% dalle $time';
  }

  @override
  String get stopOutdoor => 'All’aperto';

  @override
  String get stopOutdoorHint =>
      'Serve per gli avvisi di pioggia. Parchi e panorami lo sono già.';

  @override
  String get rainSheetTitle => 'Pioggia prevista';

  @override
  String get rainSheetStops => 'Tappe all’aperto sotto la pioggia';

  @override
  String get rainSheetDryDays => 'Giornate vicine senza pioggia';

  @override
  String get rainSheetNoDryDays =>
      'Nelle previsioni non ci sono giornate vicine senza pioggia. Puoi spostare le singole tappe dal loro menu.';

  @override
  String rainSheetSource(String source) {
    return 'Previsione oraria nelle ore della visita, da $source';
  }

  @override
  String get daySwap => 'Scambia con un’altra giornata';

  @override
  String get daySwapChoose => 'Con quale giornata?';

  @override
  String get daySwapTitle => 'Scambiare le giornate?';

  @override
  String daySwapBody(String from, String to) {
    return 'Il programma di $from passa a $to e viceversa: tappe, titolo, note e ora di partenza. Pernottamenti, spostamenti, diario e spese restano alla loro data.';
  }

  @override
  String daySwapFixedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count tappe hanno un orario fisso (prenotazioni?): controlla che valgano anche nell’altro giorno.',
      one: 'Una tappa ha un orario fisso (una prenotazione?): controlla che valga anche nell’altro giorno.',
    );
    return '$_temp0';
  }

  @override
  String get daySwapConfirm => 'Scambia';

  @override
  String get daySwapDone => 'Giornate scambiate';

  @override
  String get daySwapEmpty => 'Giornata libera';

  @override
  String get notifRainToday => 'oggi';

  @override
  String get notifRainTomorrow => 'domani';

  @override
  String notifRainExpected(String when, String time, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe all’aperto',
      one: '1 tappa all’aperto',
    );
    return 'Pioggia prevista $when dalle $time: $_temp0';
  }

  @override
  String get calendarFeedTitle => 'Calendario in abbonamento';

  @override
  String get calendarFeedButton => 'Calendario in abbonamento';

  @override
  String get calendarFeedAccountLabel => 'Calendario';

  @override
  String get calendarFeedExportHint =>
      'Tutti i tuoi viaggi, aggiornati da soli quando cambia il programma';

  @override
  String get calendarFeedIntro =>
      'Un link personale da aggiungere una volta al calendario del telefono o del computer: i tuoi viaggi compaiono lì e si aggiornano da soli quando cambia il programma.';

  @override
  String get calendarFeedCreate => 'Crea il link';

  @override
  String get calendarFeedGoogle => 'Aggiungi a Google Calendar';

  @override
  String get calendarFeedOpen => 'Apri nel calendario';

  @override
  String get calendarFeedHowTitle => 'Come si aggiunge';

  @override
  String get calendarFeedHowGoogle =>
      'Google Calendar: dal computer, Altri calendari > + > Da URL, poi incolla il link. Dall’app per Android non si può aggiungere, ma poi il calendario compare anche lì. Google lo aggiorna ogni qualche ora.';

  @override
  String get calendarFeedHowApple =>
      'Apple Calendario: sul Mac File > Nuovo abbonamento a calendario; su iPhone Impostazioni > Calendario > Account > Aggiungi account > Altro > Aggiungi calendario.';

  @override
  String get calendarFeedHowOther =>
      'Outlook: Aggiungi calendario > Sottoscrivi dal Web. Thunderbird: Nuovo calendario > Sulla rete, formato iCalendar.';

  @override
  String get calendarFeedPrivacy =>
      'Chi ha il link vede i tuoi viaggi senza entrare: tienilo per te e, se finisce in mani sbagliate, fai un nuovo link. Smette di aggiornarsi se l’account viene bloccato o se non entri nell’app per tre mesi.';

  @override
  String get calendarFeedRegenerateConfirm =>
      'Fare un nuovo link? Quello di prima smette di funzionare: andrà sostituito in ogni calendario in cui l’hai aggiunto.';

  @override
  String get calendarFeedRevokeConfirm =>
      'Ritirare il link? I calendari in cui l’hai aggiunto smetteranno di aggiornarsi.';

  @override
  String get calendarFeedOffline =>
      'Per gestire il calendario in abbonamento serve la connessione.';

  @override
  String get calendarFeedLoadFailed =>
      'Non è stato possibile leggere il calendario in abbonamento.';

  @override
  String get templatesTitle => 'Liste modello';

  @override
  String get templatesAccountLabel => 'Liste modello';

  @override
  String get templatesManageButton => 'Gestisci le liste modello';

  @override
  String get templatesUse => 'Usa una lista modello';

  @override
  String get templatesSaveAs => 'Salva come lista modello';

  @override
  String get templatesUseHint =>
      'Le voci che ci sono già nelle liste non si ripetono.';

  @override
  String get templatesEmpty =>
      'Non hai ancora liste modello. Dalle liste di un viaggio scegli “Salva come lista modello”, oppure creane una nuova.';

  @override
  String get templatesIntro =>
      'Liste da fare e bagagli da riusare: “Weekend in città”, “Montagna”, “Volo con bagaglio a mano”… Le vedi solo tu.';

  @override
  String templatesTodoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cose da fare',
      one: '1 cosa da fare',
    );
    return '$_temp0';
  }

  @override
  String templatesPackingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci nei bagagli',
      one: '1 voce nei bagagli',
    );
    return '$_temp0';
  }

  @override
  String get templatesAllPresent => 'già tutte nelle liste';

  @override
  String templatesApplied(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aggiunte $count voci da “$name”',
      one: 'Aggiunta 1 voce da “$name”',
    );
    return '$_temp0';
  }

  @override
  String templatesNothingToAdd(String name) {
    return 'Le voci di “$name” sono già tutte nelle liste.';
  }

  @override
  String get templatesName => 'Nome';

  @override
  String get templatesSaveLists => 'Liste da salvare';

  @override
  String get templatesSaveNote =>
      'Si salvano le voci con le note e “per ognuno”. Le scadenze diventano giorni prima della partenza; incaricati e spunte restano nel viaggio.';

  @override
  String get templatesReplace => 'Sostituisci';

  @override
  String get templatesReplaceHint =>
      'Hai già una lista modello con questo nome: sarà sostituita.';

  @override
  String templatesSaved(String name) {
    return 'Lista modello “$name” salvata';
  }

  @override
  String get templatesNew => 'Nuovo modello';

  @override
  String get templatesEdit => 'Modifica modello';

  @override
  String get templatesDelete => 'Elimina la lista modello';

  @override
  String templatesDeleteConfirm(String name) {
    return 'Eliminare la lista modello “$name”? I viaggi in cui l’hai usata non cambiano.';
  }

  @override
  String templatesDeleted(String name) {
    return 'Lista modello “$name” eliminata';
  }

  @override
  String get templatesAddItem => 'Aggiungi una voce';

  @override
  String get templatesNoItems => 'Nessuna voce';

  @override
  String get templatesDueDays => 'Scadenza: giorni prima della partenza';

  @override
  String get templatesDueDaysHint =>
      'Vuoto: nessuna scadenza. 0: il giorno della partenza. Negativo: durante il viaggio.';

  @override
  String templatesDueBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Scadenza $days giorni prima della partenza',
      one: 'Scadenza 1 giorno prima della partenza',
      zero: 'Scadenza il giorno della partenza',
    );
    return '$_temp0';
  }

  @override
  String templatesDueAfter(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Scadenza $days giorni dopo la partenza',
      one: 'Scadenza 1 giorno dopo la partenza',
    );
    return '$_temp0';
  }

  @override
  String get templatesErrName => 'Scrivi il nome della lista modello.';

  @override
  String get templatesErrItems => 'Aggiungi almeno una voce.';

  @override
  String get templatesErrLists => 'Scegli almeno una lista con delle voci.';

  @override
  String get templatesErrDays => 'Indica un numero di giorni da -60 a 365.';

  @override
  String get templatesLoadFailed =>
      'Non è stato possibile leggere le liste modello.';

  @override
  String offlineAddChecklistItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci da una lista modello',
      one: '1 voce da una lista modello',
      zero: 'Lista modello (nessuna voce nuova)',
    );
    return '$_temp0';
  }

  @override
  String get statusTitle => 'Stato del sistema';

  @override
  String get statusRecheck => 'Ricontrolla';

  @override
  String get statusAllGood => 'Tutto funziona';

  @override
  String get statusUnavailable => 'Stato del sistema non disponibile';

  @override
  String get statusUsersCardHint =>
      'Servizi, spazio su disco, backup e lavori periodici';

  @override
  String get statusYes => 'Sì';

  @override
  String get statusNo => 'No';

  @override
  String statusProblems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count problemi',
      one: '1 problema',
    );
    return '$_temp0';
  }

  @override
  String statusWarnings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avvisi',
      one: '1 avviso',
    );
    return '$_temp0';
  }

  @override
  String statusCheckedAt(String time) {
    return 'Controllato alle $time';
  }

  @override
  String statusLatency(int ms) {
    return '$ms ms';
  }

  @override
  String statusGroup(String group) {
    String _temp0 = intl.Intl.selectLogic(group, {
      'server': 'Server',
      'access': 'Accesso',
      'services': 'Servizi',
      'jobs': 'Lavori periodici',
      'other': '$group',
    });
    return '$_temp0';
  }

  @override
  String statusItem(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'api': 'API di Travel Planner',
      'database': 'Database',
      'storage': 'Spazio per i file',
      'databaseBackup': 'Backup del database',
      'backup': 'Backup degli allegati',
      'accessBackup': 'Backup dell’accesso',
      'authelia': 'Authelia (accesso)',
      'lldap': 'lldap (utenti e gruppi)',
      'users': 'Account',
      'valhalla': 'Percorsi (Valhalla)',
      'otp': 'Mezzi pubblici (OpenTripPlanner)',
      'photon': 'Ricerca dei luoghi (Photon)',
      'photonFallback': 'Ricerca di riserva (Photon)',
      'overpass': 'Qui vicino (Overpass)',
      'weather': 'Meteo (Open-Meteo)',
      'exchangeRates': 'Cambi (BCE)',
      'immich': 'Foto (Immich)',
      'rainJob': 'Avvisi di pioggia',
      'folderJob': 'Cartelle e foto dei viaggi',
      'ratesJob': 'Scaricamento dei cambi',
      'debtJob': 'Promemoria dei conti',
      'cleanupJob': 'Pulizia dei dati vecchi',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String statusState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'working': 'Funziona',
      'disabled': 'Disattivato',
      'notConfigured': 'Non configurato',
      'unreachable': 'Non raggiungibile',
      'timeout': 'Nessuna risposta in tempo',
      'httpError': 'Risponde con un errore',
      'slow': 'Risponde lentamente',
      'issuerMismatch': 'L’emittente non corrisponde all’indirizzo configurato: l’accesso non funziona',
      'linkOnly': 'Non controllato: c’è solo il link alla sua pagina',
      'pendingMigrations': 'Aggiornamenti del database in attesa',
      'diskLow': 'Spazio quasi esaurito',
      'diskCritical':
          'Spazio esaurito o quasi: i caricamenti possono non riuscire',
      'spaceUnknown': 'Spazio libero non leggibile',
      'backupOld': 'L’ultimo backup è vecchio',
      'backupMissing': 'Nessun backup trovato',
      'backupFailed': 'L’ultimo backup non è riuscito',
      'integrityFailed':
          'Il controllo di integrità del database ha trovato errori',
      'integrityOld': 'L’ultimo controllo di integrità è vecchio',
      'notRunYet': 'Non ancora eseguito dall’avvio',
      'jobLate': 'Fermo: non gira da troppo tempo',
      'jobFailed': 'L’ultimo giro ha dato errori',
      'other': 'Stato sconosciuto',
    });
    return '$_temp0';
  }

  @override
  String statusFact(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'version': 'Versione',
      'commit': 'Commit',
      'environment': 'Ambiente',
      'startedAt': 'Avviata',
      'runtime': 'Runtime',
      'memory': 'Memoria usata',
      'postgres': 'PostgreSQL',
      'postgis': 'PostGIS',
      'databaseSize': 'Dimensione',
      'lastMigration': 'Ultima migrazione',
      'pendingMigrations': 'Migrazioni in attesa',
      'free': 'Spazio libero',
      'total': 'Spazio totale',
      'files': 'File dei viaggi',
      'filesSize': 'Spazio dei file',
      'lastBackup': 'Ultimo backup',
      'backupSize': 'Dimensione dell’ultimo',
      'backups': 'Backup conservati',
      'lastCheck': 'Ultimo controllo di integrità',
      'url': 'Indirizzo',
      'accounts': 'Account',
      'blocked': 'Bloccati',
      'recentLogins': 'Entrati negli ultimi 30 giorni',
      'sessions': 'Sessioni aperte',
      'rainAlerts': 'Avvisi di pioggia',
      'lastRates': 'Cambi più recenti',
      'serviceUser': 'Utente di servizio',
      'serviceUserAdmin': 'Utente di servizio amministratore',
      'interval': 'Intervallo',
      'lastRun': 'Ultimo giro',
      'lastSuccess': 'Ultimo giro riuscito',
      'alertsSent': 'Avvisi inviati nell’ultimo giro',
      'tripsChecked': 'Viaggi controllati',
      'ratesDays': 'Giorni di cambi scaricati',
      'failures': 'Non riusciti',
      'queue': 'Viaggi in coda',
      'remindersSent': 'Promemoria inviati nell’ultimo giro',
      'rowsDeleted': 'Righe cancellate nell’ultimo giro',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String get accountDataLabel => 'I tuoi dati';

  @override
  String get accountExportButton => 'Esporta i miei dati';

  @override
  String get accountExportTitle => 'Esporta i miei dati';

  @override
  String get accountExportBody =>
      'Un archivio ZIP con il profilo, i luoghi salvati, le liste modello, le notifiche e i viaggi a cui partecipi (giornate, tappe, spese, liste, diario), in file JSON leggibili. Ci sono anche gli scontrini, i documenti e le foto originali che hai caricato tu. Con molte foto l’archivio è grande e lo scaricamento può durare qualche minuto.';

  @override
  String get accountExportDownload => 'Scarica';

  @override
  String get accountDeleteButton => 'Elimina l’account';

  @override
  String get accountDeleteTitle => 'Eliminare l’account?';

  @override
  String accountDeleteTitleOf(String name) {
    return 'Eliminare l’account di $name?';
  }

  @override
  String get accountDeleteIntroSelf =>
      'L’eliminazione non si può annullare. Se ti servono, prima esporta i tuoi dati.';

  @override
  String accountDeleteIntroAdmin(String name, String email) {
    return 'Account $email. L’eliminazione non si può annullare: se servono, $name può prima esportare i suoi dati dalla pagina Account.';
  }

  @override
  String get accountDeleteTripsDeleted =>
      'Viaggi eliminati (non ci sono altri partecipanti)';

  @override
  String get accountDeleteTripsHandOver =>
      'Viaggi che passano a un altro proprietario';

  @override
  String accountDeleteNewOwner(String name) {
    return 'a $name';
  }

  @override
  String get accountDeleteTripsLeft => 'Viaggi condivisi da lasciare';

  @override
  String get accountDeleteSharedData =>
      'Nei viaggi condivisi spese, documenti, liste e proposte restano al gruppo, con il nome “Account eliminato”. Diario e voti alle tappe si eliminano.';

  @override
  String get accountDeleteBalances =>
      'Saldi ancora aperti: meglio chiuderli prima, dopo potranno segnarli come pagati solo gli altri';

  @override
  String accountDeletePhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'le $count foto caricate',
      one: 'la foto caricata',
    );
    return 'Elimina anche $_temp0 nei viaggi condivisi';
  }

  @override
  String get accountDeletePhotosKept =>
      'Se non le elimini restano nell’album del viaggio, senza il nome di chi le ha caricate.';

  @override
  String get accountDeletePhotosTrash =>
      'Vanno nel cestino di Immich, che si svuota da solo dopo qualche giorno.';

  @override
  String get accountDeleteAlsoTitle => 'Si eliminano anche';

  @override
  String accountDeleteAlso(int places) {
    String _temp0 = intl.Intl.pluralLogic(
      places,
      locale: localeName,
      other: 'I $places luoghi salvati, le liste modello',
      one: 'Il luogo salvato, le liste modello',
      zero: 'Liste modello',
    );
    return '$_temp0, le notifiche e le sessioni aperte su tutti i dispositivi.';
  }

  @override
  String get accountDeleteLldapSelf =>
      'L’utente di Authelia non si elimina: entrando di nuovo troveresti un account vuoto. Per togliere anche l’accesso chiedi all’amministratore.';

  @override
  String accountDeleteLldapAdmin(String group) {
    return 'L’utente in lldap resta: per togliere anche l’accesso toglilo dal gruppo $group (Gestisci utenti), altrimenti entrando di nuovo troverà un account vuoto.';
  }

  @override
  String get accountDeleteLldapBlocked =>
      'L’account è bloccato e resta bloccato: con lo stesso utente di Authelia non si potrà più entrare, nemmeno con un account nuovo. Per riammettere la persona serve un nuovo utente in lldap.';

  @override
  String accountDeleteConfirm(String name) {
    return 'Per confermare scrivi “$name”';
  }

  @override
  String get accountDeleteOffline =>
      'Per eliminare l’account serve la connessione.';

  @override
  String accountDeleted(String name) {
    return 'Account di $name eliminato.';
  }

  @override
  String get accountDeletedName => 'Account eliminato';

  @override
  String get debtRemindersTitle => 'Promemoria dei conti';

  @override
  String get debtRemindersHint => 'Finché i tuoi conti non tornano';

  @override
  String get debtRemindersOff => 'Mai';

  @override
  String debtRemindersEvery(int days) {
    return 'Ogni $days giorni';
  }

  @override
  String get offlineEditDebtReminders => 'Promemoria dei conti';

  @override
  String notifDebtYouOwe(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'devi $amount a $count persone',
      one: 'devi $amount a $name',
    );
    return 'Conti ancora aperti: $_temp0';
  }

  @override
  String notifDebtOwedToYou(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone ti devono $amount',
      one: '$name ti deve $amount',
    );
    return 'Conti ancora aperti: $_temp0';
  }

  @override
  String get legKindFlight => 'Volo';

  @override
  String get legKindTrain => 'Treno';

  @override
  String get legKindBus => 'Bus';

  @override
  String get legKindFerry => 'Traghetto';

  @override
  String get legKindWalk => 'A piedi';

  @override
  String get legKindCar => 'Auto';

  @override
  String get legKindTaxi => 'Taxi';

  @override
  String get legKindTransit => 'Mezzi pubblici';

  @override
  String get legKindBike => 'Bici';

  @override
  String get legKindLift => 'Ci accompagnano';

  @override
  String get legKindParkingDrop => 'Lascia l’auto al parcheggio';

  @override
  String get legKindParkingPickup => 'Riprendi l’auto';

  @override
  String get legKindRentalPickup => 'Ritiro auto a noleggio';

  @override
  String get legKindRentalReturn => 'Riconsegna auto a noleggio';

  @override
  String get legKindSecurity => 'Controlli di sicurezza';

  @override
  String get legKindBaggageClaim => 'Ritiro bagagli';

  @override
  String get legKindOther => 'Altra sosta';

  @override
  String get legFamilyTicketed => 'Biglietto';

  @override
  String get legFamilyFree => 'Libera';

  @override
  String get legFamilyStop => 'Sosta';

  @override
  String get journeyHome => 'Casa';

  @override
  String get journeyHomeMine => 'La tua casa';

  @override
  String journeyHomeOf(String name) {
    return 'Casa di $name';
  }

  @override
  String get journeyUntitled => 'Spostamento';

  @override
  String get journeyYou => 'Tu';

  @override
  String journeyFromHome(String name, String time) {
    return '$name parte da casa alle $time';
  }

  @override
  String journeyYouFromHome(String time) {
    return 'Parti da casa alle $time';
  }

  @override
  String journeyLeaveAt(String time) {
    return 'Uscire alle $time';
  }

  @override
  String journeyMeeting(String time) {
    return 'Ritrovo alle $time';
  }

  @override
  String get journeyMeetingHere => 'Ritrovo qui';

  @override
  String get journeyMeetingTitle => 'Ritrovo';

  @override
  String get journeyMeetingHint =>
      'Prima del ritrovo ognuno ha le sue tratte; il ritrovo è la prima tratta di tutti.';

  @override
  String get journeyMeetingTime => 'Ora del ritrovo';

  @override
  String journeyMeetingAuto(String time) {
    return 'Vuoto = calcolata ($time)';
  }

  @override
  String get journeyMeetingNote => 'Indicazioni per il ritrovo';

  @override
  String journeyStepsShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mostra i $count passi',
      one: 'Mostra il passo',
    );
    return '$_temp0';
  }

  @override
  String get journeyStepsHide => 'Nascondi i passi';

  @override
  String get journeyBlockMenu => 'Azioni dello spostamento';

  @override
  String get journeyEdit => 'Modifica lo spostamento';

  @override
  String get journeyDefaultPosition => 'Rimetti al posto predefinito';

  @override
  String journeyLegCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tratte',
      one: '1 tratta',
      zero: 'Nessuna tratta',
    );
    return '$_temp0';
  }

  @override
  String get journeyHasWarnings => 'Orari da controllare';

  @override
  String get journeyTitleField => 'Titolo (facoltativo)';

  @override
  String get journeyDateField => 'Giorno';

  @override
  String get journeyDateHint =>
      'Serve senza biglietti né un’ora di partenza fissa: si parte quando finiscono le tappe prima.';

  @override
  String get journeyLegsTitle => 'Tratte';

  @override
  String get journeyLegsNone =>
      'Aggiungi la prima tratta: un volo, un treno, un taxi, l’auto fino al parcheggio…';

  @override
  String get journeyAddFirstLeg => 'Aggiungi la prima tratta';

  @override
  String get journeyAddLeg => 'Aggiungi tratta';

  @override
  String get journeyAddBefore => 'Aggiungi prima';

  @override
  String get journeyAddAfter => 'Aggiungi dopo';

  @override
  String get journeyLegMenu => 'Azioni della tratta';

  @override
  String get journeyLegNew => 'Nuova tratta';

  @override
  String get journeyLegEdit => 'Modifica tratta';

  @override
  String get journeyLegDelete => 'Elimina tratta';

  @override
  String get journeyDelete => 'Elimina spostamento';

  @override
  String journeyDeleteConfirm(String name) {
    return 'Eliminare “$name” con tutte le sue tratte? I documenti collegati restano, senza collegamento.';
  }

  @override
  String get journeyDefaults => 'Anticipi';

  @override
  String get journeyDefaultsTitle => 'Anticipi degli spostamenti';

  @override
  String get journeyDefaultsIntro =>
      'Valgono per tutte le tratte del viaggio che non ne hanno di propri. Un volo oltre 3500 km è intercontinentale.';

  @override
  String get journeyDefaultsReset => 'Valori predefiniti';

  @override
  String get defaultsFlightAdvance => 'In aeroporto prima di un volo';

  @override
  String get defaultsLongHaulAdvance => 'Prima di un volo intercontinentale';

  @override
  String get defaultsTrainAdvance => 'In stazione prima di un treno o un bus';

  @override
  String get defaultsFerryAdvance => 'Al porto prima di un traghetto';

  @override
  String get defaultsFlightExit => 'Per uscire dall’aeroporto';

  @override
  String get defaultsBaggageExit => 'In più con il bagaglio da stiva';

  @override
  String get defaultsFerryExit => 'Per sbarcare dal traghetto';

  @override
  String get defaultsShuttle => 'Navetta del parcheggio';

  @override
  String get defaultsFlightConnection => 'Coincidenza minima tra voli';

  @override
  String get defaultsTrainConnection => 'Coincidenza minima tra treni';

  @override
  String get minutesShort => 'min';

  @override
  String get legStopPlace => 'Dove';

  @override
  String get legPlaceRequired => 'Scegli il luogo della sosta.';

  @override
  String get legTimesRequired =>
      'Indica l’ora di partenza e di arrivo del biglietto.';

  @override
  String get legTerminal => 'Terminal';

  @override
  String legTerminalValue(String terminal) {
    return 'Terminal $terminal';
  }

  @override
  String get legCheckedBaggage => 'Bagaglio da stiva';

  @override
  String get legMargins => 'Anticipi di questa tratta';

  @override
  String legMarginsHint(int advance, int exit) {
    return 'Vuoto = quelli del viaggio: $advance min prima, $exit min per uscire';
  }

  @override
  String get legMarginsHintNew => 'Vuoto = quelli del viaggio';

  @override
  String get legAdvance => 'Anticipo';

  @override
  String get legExit => 'Per uscire';

  @override
  String get legMinConnection => 'Coincidenza minima';

  @override
  String get legDelay => 'Ritardo';

  @override
  String get legDelayHint => 'Annunciato: sposta partenza e arrivo';

  @override
  String get legDurationManual => 'Durata';

  @override
  String get legDurationManualHint => 'Vuoto = calcolata dal percorso';

  @override
  String get legDurationStop => 'Durata';

  @override
  String get legDurationStopHint => 'Vuoto = la durata tipica della sosta';

  @override
  String get legFixedDeparture => 'Partenza a un’ora fissa';

  @override
  String get legFixedDepartureHint =>
      'Senza, si parte il più tardi possibile prima di un biglietto o appena possibile dopo.';

  @override
  String get legDriver => 'Chi guida';

  @override
  String get legDriverNone => 'Nessuno indicato';

  @override
  String legDriverValue(String name) {
    return 'guida $name';
  }

  @override
  String get legDriverYou => 'guidi tu';

  @override
  String get legShuttle => 'Con navetta';

  @override
  String get legShuttleMinutes => 'Navetta';

  @override
  String legShuttleMinutesHint(int minutes) {
    return 'Vuoto = $minutes min (anticipi del viaggio)';
  }

  @override
  String get legOperator => 'Gestore';

  @override
  String get legPassengersHint =>
      'Nessuno selezionato = tutti. Prima del ritrovo ognuno può avere le sue tratte.';

  @override
  String get legTooFarWalk =>
      'Troppo lontano a piedi: cambia mezzo o aggiungi uno spostamento';

  @override
  String get legTooFarBike =>
      'Troppo lontano in bici: cambia mezzo o aggiungi uno spostamento';

  @override
  String dayTooFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tratte troppo lunghe per il mezzo',
      one: '1 tratta troppo lunga per il mezzo',
    );
    return '$_temp0';
  }

  @override
  String get legEstimated => 'durata stimata';

  @override
  String legLate(String duration) {
    return 'Si arriva $duration dopo l’ora consigliata';
  }

  @override
  String legShortConnection(String duration) {
    return 'Coincidenza di soli $duration';
  }

  @override
  String get homeLabel => 'Casa';

  @override
  String get homeNone => 'Non impostata';

  @override
  String get homeSet => 'Imposta';

  @override
  String get homeChange => 'Cambia';

  @override
  String get homeClear => 'Togli';

  @override
  String get homeHint =>
      'Da dove parti per il primo spostamento di un viaggio. Solo tu vedi dove: agli altri si mostra «parte da casa».';

  @override
  String get homePick => 'Dove abiti?';

  @override
  String get homePickHint => 'Indirizzo o luogo vicino: lo vedi solo tu.';

  @override
  String reminderJourneyTitle(int minutes, String name) {
    return 'Tra $minutes min si parte: $name';
  }

  @override
  String reminderJourneyBody(String time, String place, String leg) {
    return 'Uscire alle $time da $place ($leg)';
  }

  @override
  String reminderJourneyBodyShort(String time) {
    return 'Uscire alle $time';
  }

  @override
  String offlineEditJourney(String name) {
    return 'Spostamento “$name” modificato';
  }

  @override
  String get notifJourneyOnTimeAny => 'Di nuovo in orario';

  @override
  String notifJourneyOnTime(String leg) {
    return '$leg di nuovo in orario';
  }

  @override
  String notifJourneyLateAny(String duration) {
    return 'Ritardo di $duration';
  }

  @override
  String notifJourneyLate(String leg, String duration) {
    return '$leg in ritardo di $duration';
  }

  @override
  String notifJourneyEarlyAny(String duration) {
    return 'In anticipo di $duration';
  }

  @override
  String notifJourneyEarly(String leg, String duration) {
    return '$leg in anticipo di $duration';
  }

  @override
  String notifJourneyArrival(String what, String time) {
    return '$what: arrivo alle $time';
  }

  @override
  String notifJourneyArrivalAt(String what, String place, String time) {
    return '$what: arrivo a $place alle $time';
  }

  @override
  String parkedLevel(String level) {
    return 'Piano $level';
  }

  @override
  String parkedSpot(String spot) {
    return 'Posto $spot';
  }

  @override
  String parkedTicket(String ticket) {
    return 'Ticket $ticket';
  }

  @override
  String parkedCarAt(String place) {
    return 'Auto lasciata a $place';
  }

  @override
  String rentalPickedUpAt(String place) {
    return 'Auto ritirata a $place';
  }

  @override
  String parkedCarValue(String where) {
    return 'Auto: $where';
  }

  @override
  String get parkedCarUnknown => 'Non è stato segnato dove è rimasta l’auto.';

  @override
  String get parkedCarAddPhoto => 'Foto dell’auto';

  @override
  String get parkedCarPhotoQueued => 'Foto aggiunta: parte appena c’è rete.';

  @override
  String get parkedCarTitle => 'Dove ho lasciato l’auto';

  @override
  String get parkedCarHint =>
      'Da segnare quando la lasci: al ritorno lo ritrovi nella sosta per riprenderla.';

  @override
  String get parkedLevelField => 'Piano';

  @override
  String get parkedSpotField => 'Fila o posto';

  @override
  String get parkedTicketField => 'Numero del ticket';

  @override
  String get parkedNoteField => 'Indicazioni';

  @override
  String get parkedNoteHint => 'Es. vicino all’ascensore blu';

  @override
  String get parkedCarPhotoLater =>
      'Salvata la sosta, potrai aggiungere le foto dell’auto.';

  @override
  String get legRate => 'Tariffa';

  @override
  String get legRateHint => 'Come testo, es. 12 € al giorno';

  @override
  String legRateValue(String rate) {
    return 'Tariffa $rate';
  }

  @override
  String get legOpeningHours => 'Orari';

  @override
  String get legOpeningHoursHint => 'Es. 6–24, chiavi alla cassa';

  @override
  String legOpeningHoursValue(String hours) {
    return 'Orari: $hours';
  }

  @override
  String get legPairedParking => 'Dove l’hai lasciata';

  @override
  String get legPairedRental => 'Dove l’hai ritirata';

  @override
  String get legPairedNone => 'Nessuna';

  @override
  String get legPairedNoneParking =>
      'Nel viaggio non c’è ancora una sosta in cui si lascia l’auto.';

  @override
  String get legPairedNoneRental =>
      'Nel viaggio non c’è ancora il ritiro di un’auto a noleggio.';

  @override
  String get legNeedsTimes => 'Orari da completare';

  @override
  String get legNeedsTimesHint =>
      'Biglietto da completare: indica giorno e ora di partenza e di arrivo.';

  @override
  String legDelayed(String duration) {
    return 'In ritardo di $duration';
  }

  @override
  String legEarly(String duration) {
    return 'In anticipo di $duration';
  }

  @override
  String legDelayTitle(String leg) {
    return 'Ritardo: $leg';
  }

  @override
  String get legDelayIntro =>
      'Il resto dello spostamento si sposta e chi fa la tratta riceve un avviso con l’ora d’arrivo.';

  @override
  String get legDelayOnTime => 'In orario';

  @override
  String get legDelayAction => 'Indica un ritardo';

  @override
  String get legDelaySaved =>
      'Ritardo indicato: chi fa la tratta riceve un avviso.';

  @override
  String get legAddExpense => 'Aggiungi come spesa';

  @override
  String legExpenseValue(String amount) {
    return 'Spesa segnata: $amount';
  }

  @override
  String expenseFromLeg(String leg) {
    return 'Dalla tratta: $leg';
  }

  @override
  String get journeyReverse => 'Crea il ritorno';

  @override
  String get journeyReverseIntro =>
      'Le tratte si rovesciano: i biglietti restano da completare con orari, numero e prenotazione.';

  @override
  String get journeyReverseIntroTicket =>
      'Le tratte si rovesciano. Del biglietto puoi scrivere già orari e numero; prenotazione e posti si completano dopo.';

  @override
  String get journeyReverseCreatedTimed =>
      'Ritorno creato con gli orari del biglietto.';

  @override
  String get journeyReverseCreate => 'Crea';

  @override
  String get journeyReverseCreated =>
      'Ritorno creato: completa i biglietti con orari e numero.';

  @override
  String get journeyQuickStart => 'Come ci vai?';

  @override
  String get journeyQuickStartHint =>
      'Un modello o tre domande preparano le tratte; poi completi orari e dettagli.';

  @override
  String get journeyWizardOpen => 'Rispondi a tre domande';

  @override
  String get journeyLegsOneByOne => 'Oppure aggiungi le tratte una per una.';

  @override
  String get templateCarParkingFlight => 'Auto + parcheggio + volo';

  @override
  String get templateTrainFlight => 'Treno + volo';

  @override
  String get templateFlightShuttle => 'Volo + navetta';

  @override
  String get wizardTitle => 'Nuovo spostamento';

  @override
  String wizardStep(int step, int total) {
    return 'Domanda $step di $total';
  }

  @override
  String get wizardBack => 'Indietro';

  @override
  String get wizardNext => 'Avanti';

  @override
  String get wizardCreate => 'Crea lo spostamento';

  @override
  String get wizardMainQuestion => 'Con cosa viaggi?';

  @override
  String get wizardTicketTimes => 'Orari del biglietto, se li sai già';

  @override
  String get wizardTimesLater =>
      'Orari locali come sul biglietto. Se non li sai ancora lasciali vuoti: si completano dopo nella tratta, con prenotazione e posti.';

  @override
  String wizardApproachQuestion(String place) {
    return 'Come arrivi a $place?';
  }

  @override
  String wizardOnwardQuestion(String place) {
    return 'Da $place come prosegui?';
  }

  @override
  String get wizardOrigin => 'Da dove parti';

  @override
  String get wizardDestination => 'Dove vai';

  @override
  String get wizardAirportFrom => 'Aeroporto di partenza';

  @override
  String get wizardAirportTo => 'Aeroporto di arrivo';

  @override
  String get wizardStationFrom => 'Stazione di partenza';

  @override
  String get wizardStationTo => 'Stazione di arrivo';

  @override
  String get wizardPortFrom => 'Porto di partenza';

  @override
  String get wizardPortTo => 'Porto di arrivo';

  @override
  String get wizardCarParking => 'Auto e parcheggio';

  @override
  String get wizardAlreadyThere => 'Sono già lì';

  @override
  String get wizardShuttle => 'Navetta';

  @override
  String get wizardRental => 'Auto a noleggio';

  @override
  String get wizardPickedUp => 'Mi vengono a prendere';

  @override
  String get wizardNothingAfter => 'Niente';

  @override
  String get wizardParkingHint =>
      'Il parcheggio si mette alla partenza, con la navetta: luogo, tariffa e posto si cambiano nella sosta.';

  @override
  String get wizardOriginRequired => 'Indica da dove parti.';

  @override
  String get wizardDestinationRequired => 'Indica dove vai.';

  @override
  String offlineStepDone(String step) {
    return 'Passo fatto: $step';
  }

  @override
  String offlineStepUndone(String step) {
    return 'Passo da fare: $step';
  }

  @override
  String get docKindIdCard => 'Carta d’identità';

  @override
  String get docKindPassport => 'Passaporto';

  @override
  String get docKindVisa => 'Visto';

  @override
  String get docKindTravelAuthorization =>
      'Autorizzazione al viaggio (ESTA, eTA...)';

  @override
  String get docKindDrivingLicence => 'Patente';

  @override
  String docNeedsPassport(String place) {
    return 'Per $place serve il passaporto, valido fino alla fine del viaggio.';
  }

  @override
  String docExpired(String kind, String country, String date) {
    return '$kind ($country) ha superato la scadenza del $date.';
  }

  @override
  String docExpiresDuring(String kind, String country, String date) {
    return '$kind ($country) scade il $date, prima della fine del viaggio.';
  }

  @override
  String get docsLabel => 'Documenti';

  @override
  String get docsNone => 'Nessun documento';

  @override
  String docExpiresOn(String date) {
    return 'scade il $date';
  }

  @override
  String get docsHint =>
      'Tipo, paese e scadenza dei tuoi documenti: li vedi solo tu, per gli avvisi nei viaggi.';

  @override
  String get docsAdd => 'Aggiungi documento';

  @override
  String get docsEdit => 'Modifica documento';

  @override
  String get docsKind => 'Tipo';

  @override
  String get docsCountry => 'Paese';

  @override
  String get docsExpires => 'Scadenza';

  @override
  String get docsNoNumbers =>
      'Il numero del documento non serve e non si salva.';

  @override
  String get legBaggageAllowance => 'Franchigia bagagli';

  @override
  String get legBaggageAllowanceHint =>
      'Es. 1 bagaglio a mano 10 kg + 1 in stiva 23 kg';

  @override
  String get legCheckInHours => 'Check-in online da';

  @override
  String get legCheckInHoursHint => 'Ore prima della partenza';

  @override
  String get hoursShort => 'h';

  @override
  String get legCheckInUrl => 'Link del check-in';

  @override
  String get todayJourneyDone => 'Tutti i passi fatti';

  @override
  String todayStepsDone(int done, int total) {
    return '$done di $total passi fatti';
  }

  @override
  String meetingOnTheWay(String name) {
    return '$name: in arrivo';
  }

  @override
  String meetingArrived(String name, String time) {
    return '$name: al ritrovo dalle $time';
  }

  @override
  String get todayStepNavigate => 'Naviga';

  @override
  String get todayCheckIn => 'Check-in online';

  @override
  String get todayCheckInFailed => 'Non riesco ad aprire il check-in.';

  @override
  String zoneShift(String shift) {
    return 'Fuso orario: $shift';
  }

  @override
  String get jetLagEast => 'jet lag: a letto prima e luce al mattino';

  @override
  String get jetLagWest => 'jet lag: luce nel pomeriggio, svegli fino a sera';

  @override
  String reminderShuttleTitle(int minutes) {
    return 'Navetta tra $minutes min';
  }

  @override
  String reminderShuttleBody(String time, String place) {
    return 'La navetta per il terminal parte alle $time da $place';
  }

  @override
  String reminderBoardingTitle(String leg) {
    return 'Imbarco a breve: $leg';
  }

  @override
  String reminderBoardingBody(String boarding, String departure) {
    return 'Imbarco verso le $boarding, partenza alle $departure';
  }

  @override
  String reminderCheckInTitle(String leg) {
    return 'Check-in online aperto: $leg';
  }

  @override
  String reminderCheckInBody(String date, String time) {
    return 'Partenza $date alle $time';
  }

  @override
  String get packingAllowances => 'Franchigia bagagli';

  @override
  String get packingLiquidsWord => 'liquidi';

  @override
  String get packingLiquids =>
      'Liquidi in busta trasparente (max 100 ml ciascuno)';

  @override
  String get packingLiquidsAdd => 'Con un volo: aggiungi i liquidi in busta';

  @override
  String get serverTitle => 'Il tuo server';

  @override
  String get serverHint =>
      'Travel Planner funziona con il server del tuo gruppo. Scrivi il suo indirizzo: te lo dà chi lo gestisce.';

  @override
  String get serverLabel => 'Indirizzo del server';

  @override
  String get serverContinue => 'Continua';

  @override
  String get serverChange => 'Cambia';

  @override
  String get serverChangeTitle => 'Cambia server';

  @override
  String get serverChangeHint =>
      'Uscirai dal tuo account e l’app si riavvierà. Viaggi e mappe salvati sul telefono si cancellano; quelli sul server restano.';

  @override
  String serverCurrent(String server) {
    return 'Server: $server';
  }

  @override
  String get accountServer => 'Server';

  @override
  String get serverErrorInvalid =>
      'Questo non sembra un indirizzo. Scrivilo come viaggi.example.com.';

  @override
  String get serverErrorInsecure =>
      'Serve un indirizzo https://: con http:// accesso e viaggi passerebbero in chiaro su Internet.';

  @override
  String get serverErrorUnreachable =>
      'Il server non risponde. Controlla l’indirizzo e la connessione.';

  @override
  String get serverErrorCertificate =>
      'Il certificato di questo server non è valido. Avvisa chi lo gestisce.';

  @override
  String get serverErrorOther =>
      'A questo indirizzo non c’è un server Travel Planner.';

  @override
  String get serverErrorSave =>
      'Non è stato possibile salvare l’indirizzo. Riprova.';

  @override
  String get serverPendingTitle =>
      'Cambiare server senza inviare le modifiche?';

  @override
  String serverPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ci sono $count modifiche fatte offline non ancora inviate: cambiando server andranno perse. Torna online per inviarle.',
      one: 'C’è una modifica fatta offline non ancora inviata: cambiando server andrà persa. Torna online per inviarla.',
    );
    return '$_temp0';
  }

  @override
  String get serverChangeAnyway => 'Cambia comunque';

  @override
  String get serverOldUnreachableTitle => 'Il server attuale non risponde';

  @override
  String serverOldUnreachable(String server) {
    return 'Puoi cambiare lo stesso. Il telefono dimentica subito il tuo accesso a $server; sul server la sessione resta aperta finché non scade da sola.';
  }

  @override
  String get serverRestart =>
      'Per completare il cambio di server chiudi l’app e riaprila.';

  @override
  String get loginSessionExpired =>
      'La sessione è scaduta: accedi di nuovo per continuare.';

  @override
  String loginSessionExpiredWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count modifiche non ancora inviate sono conservate su questo dispositivo: partiranno',
      one: 'Una modifica non ancora inviata è conservata su questo dispositivo: partirà',
    );
    return 'La sessione è scaduta. $_temp0 quando rientri con lo stesso account.';
  }

  @override
  String get offlineServerOutdated =>
      'Il server non conosce ancora questa funzione: va aggiornato. La modifica resta in attesa.';

  @override
  String get offlineFileMissing => 'Il file non è più sul dispositivo.';

  @override
  String get offlineStuckShort => 'Invio in attesa';

  @override
  String get offlineStuck =>
      'Il server non è riuscito a salvare qualche modifica: l’app riprova da sola.';

  @override
  String get offlineQueueTitle => 'Da inviare';

  @override
  String get offlineQueueEmpty => 'È stato inviato tutto.';

  @override
  String get offlineDiscard => 'Rinuncia';

  @override
  String get offlineDiscardTitle => 'Rinunciare a questa modifica?';

  @override
  String offlineDiscardMessage(String name) {
    return '“$name” non sarà inviata e andrà persa. Le altre restano in coda.';
  }

  @override
  String tripShortenNights(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pernottamenti',
      one: '1 pernottamento',
    );
    return 'le ultime notti di $_temp0';
  }

  @override
  String legHomeLocked(String name) {
    return 'Passa dalla Casa di $name: partenza, arrivo e mezzo li cambia solo $name.';
  }

  @override
  String get passTitle => 'Carta d’imbarco';

  @override
  String get passImport => 'Da una carta d’imbarco';

  @override
  String get passUnreadable =>
      'Il file non si legge: serve la carta d’imbarco in formato .pkpass, quella che si aggiunge al Wallet.';

  @override
  String get passNotBoarding =>
      'Questo file è un altro tipo di biglietto: qui si leggono solo le carte d’imbarco.';

  @override
  String get passDestination => 'Dove salvarla';

  @override
  String get passNewJourney => 'Nuovo spostamento';

  @override
  String passComplete(String ticket) {
    return 'Completa $ticket';
  }

  @override
  String passAddTo(String journey) {
    return 'Aggiungi a $journey';
  }

  @override
  String get passDepartureUncertain =>
      'L’ora di partenza potrebbe essere quella dell’imbarco: controllala sul biglietto.';

  @override
  String get passArrivalMissing =>
      'La carta d’imbarco non dice quando si arriva: scrivilo tu. Senza, il biglietto resta da completare e la partenza va nelle note.';

  @override
  String get passArrivalKept =>
      'La carta d’imbarco non dice quando si arriva: scrivilo tu, altrimenti nel biglietto restano gli orari che ci sono già.';

  @override
  String get passTimesMissing =>
      'Gli orari non sono sulla carta d’imbarco: scrivili tu, o lasciali vuoti e completa il biglietto dopo. Sono orari locali.';

  @override
  String passOutsideTrip(String date) {
    return 'Il $date è fuori dalle date del viaggio.';
  }

  @override
  String get passReplace => 'Sostituisci i dati già scritti';

  @override
  String passReplaceHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dati sono diversi da quelli del biglietto nel viaggio.',
      one: 'Un dato è diverso da quello del biglietto nel viaggio.',
    );
    return '$_temp0';
  }

  @override
  String get passAttach => 'Aggiungi il file ai documenti';

  @override
  String get passAttachHint =>
      'Lo vede tutto il gruppo, con il nome del passeggero e il codice a barre.';

  @override
  String passDepartureNote(String date, String time) {
    return 'Partenza letta dalla carta d’imbarco: $date, $time';
  }

  @override
  String get passDepartureRequired =>
      'Scrivi anche l’ora di partenza, o togli quella di arrivo.';

  @override
  String get passSaved => 'Biglietto salvato.';

  @override
  String get passSavedAttached =>
      'Biglietto salvato. Il file arriva tra i documenti appena c’è rete.';

  @override
  String get incomingTripTitle => 'In quale viaggio?';

  @override
  String get incomingNoTrips =>
      'Non ci sono viaggi che puoi modificare: creane uno e condividi di nuovo.';

  @override
  String get incomingUnsupported =>
      'Da un’altra app si aggiungono PDF, immagini, testi, carte d’imbarco e link di luoghi.';

  @override
  String get incomingUnreadable =>
      'Il file condiviso non si legge: riprova dall’app di partenza.';

  @override
  String get incomingContinue => 'Continua';

  @override
  String get incomingPlaceTitle => 'Salva un luogo';

  @override
  String get incomingPlaceLooking => 'Cerco il luogo del link…';

  @override
  String get incomingPlacePoint => 'Il punto del link';

  @override
  String get incomingPlaceName => 'Nome del luogo';

  @override
  String get incomingPlaceNameRequired => 'Dai un nome al luogo.';

  @override
  String get incomingPlacePick => 'Scegli il luogo da salvare.';

  @override
  String get incomingPlaceResults =>
      'Oppure uno di questi, con indirizzo e orari';

  @override
  String get incomingPlaceTrip => 'Aggiungi anche a un viaggio';

  @override
  String get incomingPlaceNoTrip => 'Solo ai miei luoghi';

  @override
  String get incomingPlaceDay => 'Giornata';

  @override
  String incomingPlaceSaved(String name) {
    return '“$name” è nei tuoi luoghi.';
  }

  @override
  String incomingPlaceAdded(String name) {
    return '“$name” è nel viaggio e nei tuoi luoghi.';
  }
}
