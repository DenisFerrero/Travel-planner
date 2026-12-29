import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('it'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In it, this message translates to:
  /// **'Travel Planner'**
  String get appTitle;

  /// No description provided for @commonRetry.
  ///
  /// In it, this message translates to:
  /// **'Riprova'**
  String get commonRetry;

  /// No description provided for @commonCancel.
  ///
  /// In it, this message translates to:
  /// **'Annulla'**
  String get commonCancel;

  /// No description provided for @commonClose.
  ///
  /// In it, this message translates to:
  /// **'Chiudi'**
  String get commonClose;

  /// No description provided for @commonSave.
  ///
  /// In it, this message translates to:
  /// **'Salva'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina'**
  String get commonDelete;

  /// No description provided for @navTrips.
  ///
  /// In it, this message translates to:
  /// **'Viaggi'**
  String get navTrips;

  /// No description provided for @navPlaces.
  ///
  /// In it, this message translates to:
  /// **'Luoghi'**
  String get navPlaces;

  /// No description provided for @navUsers.
  ///
  /// In it, this message translates to:
  /// **'Utenti'**
  String get navUsers;

  /// No description provided for @navAccount.
  ///
  /// In it, this message translates to:
  /// **'Account'**
  String get navAccount;

  /// No description provided for @navNotifications.
  ///
  /// In it, this message translates to:
  /// **'Notifiche'**
  String get navNotifications;

  /// No description provided for @notificationsTitle.
  ///
  /// In it, this message translates to:
  /// **'Notifiche'**
  String get notificationsTitle;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In it, this message translates to:
  /// **'Segna tutte come lette'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessuna notifica'**
  String get notificationsEmptyTitle;

  /// No description provided for @notificationsEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Qui trovi le modifiche degli altri ai viaggi a cui partecipi e le spese che ti riguardano.'**
  String get notificationsEmptyBody;

  /// No description provided for @notificationsLoadMore.
  ///
  /// In it, this message translates to:
  /// **'Mostra le precedenti'**
  String get notificationsLoadMore;

  /// No description provided for @notifTripChanged.
  ///
  /// In it, this message translates to:
  /// **'{actor} {count, plural, =1{ha modificato il programma} other{ha fatto {count} modifiche al programma}}'**
  String notifTripChanged(String actor, int count);

  /// No description provided for @notifMemberAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} ti ha aggiunto al viaggio ({role})'**
  String notifMemberAdded(String actor, String role);

  /// No description provided for @notifRoleChanged.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha cambiato il tuo ruolo: {role}'**
  String notifRoleChanged(String actor, String role);

  /// No description provided for @notifMemberRemoved.
  ///
  /// In it, this message translates to:
  /// **'{actor} ti ha tolto dal viaggio'**
  String notifMemberRemoved(String actor);

  /// No description provided for @notifExpenseAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha aggiunto la spesa “{subject}” ({amount})'**
  String notifExpenseAdded(String actor, String subject, String amount);

  /// No description provided for @notifExpenseChanged.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha modificato la spesa “{subject}” ({amount})'**
  String notifExpenseChanged(String actor, String subject, String amount);

  /// No description provided for @notifExpenseDeleted.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha eliminato la spesa “{subject}”'**
  String notifExpenseDeleted(String actor, String subject);

  /// No description provided for @notifAttachmentAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha caricato “{subject}”'**
  String notifAttachmentAdded(String actor, String subject);

  /// No description provided for @notifTripDeleted.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha eliminato il viaggio'**
  String notifTripDeleted(String actor);

  /// No description provided for @notifJustNow.
  ///
  /// In it, this message translates to:
  /// **'adesso'**
  String get notifJustNow;

  /// No description provided for @notifMinutesAgo.
  ///
  /// In it, this message translates to:
  /// **'{minutes} min fa'**
  String notifMinutesAgo(int minutes);

  /// No description provided for @notifHoursAgo.
  ///
  /// In it, this message translates to:
  /// **'{hours} h fa'**
  String notifHoursAgo(int hours);

  /// No description provided for @notifYesterday.
  ///
  /// In it, this message translates to:
  /// **'ieri, {time}'**
  String notifYesterday(String time);

  /// No description provided for @errorNoServer.
  ///
  /// In it, this message translates to:
  /// **'Impossibile contattare il server. Controlla la connessione e riprova.'**
  String get errorNoServer;

  /// No description provided for @errorGeneric.
  ///
  /// In it, this message translates to:
  /// **'Si è verificato un errore (codice {code}). Riprova.'**
  String errorGeneric(int code);

  /// No description provided for @offlineNotSaved.
  ///
  /// In it, this message translates to:
  /// **'Sei offline e questi dati non sono salvati sul dispositivo. Riprova quando torna la connessione.'**
  String get offlineNotSaved;

  /// No description provided for @offlineNeedsConnection.
  ///
  /// In it, this message translates to:
  /// **'Sei offline: questa modifica richiede la connessione. Da offline puoi cambiare i dettagli di tappe, giornate e spostamenti, non gli orari dei biglietti.'**
  String get offlineNeedsConnection;

  /// No description provided for @offlineEditStop.
  ///
  /// In it, this message translates to:
  /// **'Modifica della tappa “{name}”'**
  String offlineEditStop(String name);

  /// No description provided for @offlineDeleteStop.
  ///
  /// In it, this message translates to:
  /// **'Eliminazione della tappa “{name}”'**
  String offlineDeleteStop(String name);

  /// No description provided for @offlineEditDay.
  ///
  /// In it, this message translates to:
  /// **'Modifica di {day}'**
  String offlineEditDay(String day);

  /// No description provided for @offlineDeleteExpense.
  ///
  /// In it, this message translates to:
  /// **'Eliminazione della spesa “{name}”'**
  String offlineDeleteExpense(String name);

  /// No description provided for @offlineNewExpense.
  ///
  /// In it, this message translates to:
  /// **'Nuova spesa “{name}”'**
  String offlineNewExpense(String name);

  /// No description provided for @offlineEditExpense.
  ///
  /// In it, this message translates to:
  /// **'Modifica della spesa “{name}”'**
  String offlineEditExpense(String name);

  /// No description provided for @formerMember.
  ///
  /// In it, this message translates to:
  /// **'Ex partecipante'**
  String get formerMember;

  /// No description provided for @loginTagline.
  ///
  /// In it, this message translates to:
  /// **'Luoghi, giornate e percorsi in un unico piano.'**
  String get loginTagline;

  /// No description provided for @loginTitle.
  ///
  /// In it, this message translates to:
  /// **'Accedi'**
  String get loginTitle;

  /// No description provided for @loginHint.
  ///
  /// In it, this message translates to:
  /// **'Entri con il tuo account di Travel Planner, lo stesso delle foto: si apre la pagina di accesso e poi torni qui.'**
  String get loginHint;

  /// No description provided for @loginInviteOnly.
  ///
  /// In it, this message translates to:
  /// **'Se non hai ancora un account, chiedi all’amministratore di crearlo.'**
  String get loginInviteOnly;

  /// No description provided for @loginErrorUnauthorized.
  ///
  /// In it, this message translates to:
  /// **'Il tuo account non è abilitato a Travel Planner. Chiedi all’amministratore di aggiungerti.'**
  String get loginErrorUnauthorized;

  /// No description provided for @loginErrorExpired.
  ///
  /// In it, this message translates to:
  /// **'L’accesso è scaduto. Riprova.'**
  String get loginErrorExpired;

  /// No description provided for @loginErrorDisabled.
  ///
  /// In it, this message translates to:
  /// **'Il tuo account è stato bloccato dall’amministratore.'**
  String get loginErrorDisabled;

  /// No description provided for @loginErrorUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Il servizio di accesso non risponde. Riprova tra qualche minuto.'**
  String get loginErrorUnavailable;

  /// No description provided for @loginErrorFailed.
  ///
  /// In it, this message translates to:
  /// **'Accesso non riuscito. Riprova.'**
  String get loginErrorFailed;

  /// No description provided for @loginErrorNetwork.
  ///
  /// In it, this message translates to:
  /// **'Server non raggiungibile. Controlla la connessione e riprova.'**
  String get loginErrorNetwork;

  /// No description provided for @fieldEmail.
  ///
  /// In it, this message translates to:
  /// **'Email'**
  String get fieldEmail;

  /// No description provided for @adminNever.
  ///
  /// In it, this message translates to:
  /// **'Mai'**
  String get adminNever;

  /// No description provided for @adminManageUsers.
  ///
  /// In it, this message translates to:
  /// **'Gestisci utenti'**
  String get adminManageUsers;

  /// No description provided for @adminUsersHint.
  ///
  /// In it, this message translates to:
  /// **'Utenti e gruppi si gestiscono nella pagina degli utenti: chi è nel gruppo «{access}» può entrare, chi è in «{admin}» è amministratore. Un account compare qui dopo il primo accesso. Bloccandolo qui le sue sessioni si chiudono subito.'**
  String adminUsersHint(String access, String admin);

  /// No description provided for @fieldName.
  ///
  /// In it, this message translates to:
  /// **'Nome'**
  String get fieldName;

  /// No description provided for @fieldRole.
  ///
  /// In it, this message translates to:
  /// **'Ruolo'**
  String get fieldRole;

  /// No description provided for @adminLastLogin.
  ///
  /// In it, this message translates to:
  /// **'Ultimo accesso'**
  String get adminLastLogin;

  /// No description provided for @adminLastLoginValue.
  ///
  /// In it, this message translates to:
  /// **'Ultimo accesso: {value}'**
  String adminLastLoginValue(String value);

  /// No description provided for @adminActive.
  ///
  /// In it, this message translates to:
  /// **'Attivo'**
  String get adminActive;

  /// No description provided for @roleUser.
  ///
  /// In it, this message translates to:
  /// **'Utente'**
  String get roleUser;

  /// No description provided for @roleAdmin.
  ///
  /// In it, this message translates to:
  /// **'Amministratore'**
  String get roleAdmin;

  /// No description provided for @accountLogoutPendingTitle.
  ///
  /// In it, this message translates to:
  /// **'Uscire senza inviare le modifiche?'**
  String get accountLogoutPendingTitle;

  /// No description provided for @accountLogoutPending.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{C’è una modifica fatta offline non ancora inviata: uscendo andrà persa. Torna online per inviarla.} other{Ci sono {count} modifiche fatte offline non ancora inviate: uscendo andranno perse. Torna online per inviarle.}}'**
  String accountLogoutPending(int count);

  /// No description provided for @accountLogoutAnyway.
  ///
  /// In it, this message translates to:
  /// **'Esci comunque'**
  String get accountLogoutAnyway;

  /// No description provided for @accountLogout.
  ///
  /// In it, this message translates to:
  /// **'Esci'**
  String get accountLogout;

  /// No description provided for @accountLanguage.
  ///
  /// In it, this message translates to:
  /// **'Lingua'**
  String get accountLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In it, this message translates to:
  /// **'Dispositivo'**
  String get languageSystem;

  /// No description provided for @accountTheme.
  ///
  /// In it, this message translates to:
  /// **'Tema'**
  String get accountTheme;

  /// No description provided for @themeSystem.
  ///
  /// In it, this message translates to:
  /// **'Dispositivo'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In it, this message translates to:
  /// **'Chiaro'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In it, this message translates to:
  /// **'Scuro'**
  String get themeDark;

  /// No description provided for @placeCategorySight.
  ///
  /// In it, this message translates to:
  /// **'Da vedere'**
  String get placeCategorySight;

  /// No description provided for @placeCategoryMuseum.
  ///
  /// In it, this message translates to:
  /// **'Museo'**
  String get placeCategoryMuseum;

  /// No description provided for @placeCategoryRestaurant.
  ///
  /// In it, this message translates to:
  /// **'Ristorante'**
  String get placeCategoryRestaurant;

  /// No description provided for @placeCategoryCafe.
  ///
  /// In it, this message translates to:
  /// **'Caffè'**
  String get placeCategoryCafe;

  /// No description provided for @placeCategoryBar.
  ///
  /// In it, this message translates to:
  /// **'Bar'**
  String get placeCategoryBar;

  /// No description provided for @placeCategoryShop.
  ///
  /// In it, this message translates to:
  /// **'Negozio'**
  String get placeCategoryShop;

  /// No description provided for @placeCategoryPark.
  ///
  /// In it, this message translates to:
  /// **'Parco'**
  String get placeCategoryPark;

  /// No description provided for @placeCategoryViewpoint.
  ///
  /// In it, this message translates to:
  /// **'Panorama'**
  String get placeCategoryViewpoint;

  /// No description provided for @placeCategoryAccommodation.
  ///
  /// In it, this message translates to:
  /// **'Alloggio'**
  String get placeCategoryAccommodation;

  /// No description provided for @placeCategoryTransport.
  ///
  /// In it, this message translates to:
  /// **'Trasporti'**
  String get placeCategoryTransport;

  /// No description provided for @placeCategoryOther.
  ///
  /// In it, this message translates to:
  /// **'Altro'**
  String get placeCategoryOther;

  /// No description provided for @placesDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare il luogo?'**
  String get placesDeleteTitle;

  /// No description provided for @placesDeleteBody.
  ///
  /// In it, this message translates to:
  /// **'“{name}” sparirà dai tuoi luoghi. Le tappe dei viaggi che lo usano restano.'**
  String placesDeleteBody(String name);

  /// No description provided for @placesAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi luogo'**
  String get placesAdd;

  /// No description provided for @placesSearchHint.
  ///
  /// In it, this message translates to:
  /// **'Cerca tra i tuoi luoghi'**
  String get placesSearchHint;

  /// No description provided for @placesEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessun luogo salvato'**
  String get placesEmptyTitle;

  /// No description provided for @placesEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Salva musei, ristoranti e panorami che vuoi vedere: li ritrovi qui quando costruisci le giornate di un viaggio.'**
  String get placesEmptyBody;

  /// No description provided for @placesNoMatch.
  ///
  /// In it, this message translates to:
  /// **'Nessun luogo corrisponde alla ricerca.'**
  String get placesNoMatch;

  /// No description provided for @deleteNamed.
  ///
  /// In it, this message translates to:
  /// **'Elimina {name}'**
  String deleteNamed(String name);

  /// No description provided for @placesSaved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” salvato nei tuoi luoghi.'**
  String placesSaved(String name);

  /// No description provided for @placesSearchOsm.
  ///
  /// In it, this message translates to:
  /// **'Cerca su OpenStreetMap'**
  String get placesSearchOsm;

  /// No description provided for @placesCollectionOptional.
  ///
  /// In it, this message translates to:
  /// **'Collezione (facoltativa)'**
  String get placesCollectionOptional;

  /// No description provided for @placesNoCollection.
  ///
  /// In it, this message translates to:
  /// **'Nessuna'**
  String get placesNoCollection;

  /// No description provided for @placesSearchPrompt.
  ///
  /// In it, this message translates to:
  /// **'Scrivi il nome di un luogo, una via o una città.'**
  String get placesSearchPrompt;

  /// No description provided for @placesNoResults.
  ///
  /// In it, this message translates to:
  /// **'Nessun risultato.'**
  String get placesNoResults;

  /// No description provided for @modeWalk.
  ///
  /// In it, this message translates to:
  /// **'A piedi'**
  String get modeWalk;

  /// No description provided for @modeBike.
  ///
  /// In it, this message translates to:
  /// **'Bici'**
  String get modeBike;

  /// No description provided for @modeCar.
  ///
  /// In it, this message translates to:
  /// **'Auto'**
  String get modeCar;

  /// No description provided for @modeTransit.
  ///
  /// In it, this message translates to:
  /// **'Mezzi'**
  String get modeTransit;

  /// No description provided for @modeWalkPhrase.
  ///
  /// In it, this message translates to:
  /// **'a piedi'**
  String get modeWalkPhrase;

  /// No description provided for @modeBikePhrase.
  ///
  /// In it, this message translates to:
  /// **'in bici'**
  String get modeBikePhrase;

  /// No description provided for @modeCarPhrase.
  ///
  /// In it, this message translates to:
  /// **'in auto'**
  String get modeCarPhrase;

  /// No description provided for @modeTransitPhrase.
  ///
  /// In it, this message translates to:
  /// **'con i mezzi'**
  String get modeTransitPhrase;

  /// No description provided for @roleViewer.
  ///
  /// In it, this message translates to:
  /// **'Può vedere'**
  String get roleViewer;

  /// No description provided for @roleEditor.
  ///
  /// In it, this message translates to:
  /// **'Può modificare'**
  String get roleEditor;

  /// No description provided for @roleOwner.
  ///
  /// In it, this message translates to:
  /// **'Proprietario'**
  String get roleOwner;

  /// No description provided for @transitBus.
  ///
  /// In it, this message translates to:
  /// **'Bus'**
  String get transitBus;

  /// No description provided for @transitTram.
  ///
  /// In it, this message translates to:
  /// **'Tram'**
  String get transitTram;

  /// No description provided for @transitSubway.
  ///
  /// In it, this message translates to:
  /// **'Metro'**
  String get transitSubway;

  /// No description provided for @transitRail.
  ///
  /// In it, this message translates to:
  /// **'Treno'**
  String get transitRail;

  /// No description provided for @transitFunicular.
  ///
  /// In it, this message translates to:
  /// **'Funicolare'**
  String get transitFunicular;

  /// No description provided for @transitFerry.
  ///
  /// In it, this message translates to:
  /// **'Traghetto'**
  String get transitFerry;

  /// No description provided for @transitWalk.
  ///
  /// In it, this message translates to:
  /// **'A piedi'**
  String get transitWalk;

  /// No description provided for @transitCableCar.
  ///
  /// In it, this message translates to:
  /// **'Funivia'**
  String get transitCableCar;

  /// No description provided for @transitThen.
  ///
  /// In it, this message translates to:
  /// **'{first}, poi {next}'**
  String transitThen(Object first, Object next);

  /// No description provided for @expenseLodging.
  ///
  /// In it, this message translates to:
  /// **'Alloggio'**
  String get expenseLodging;

  /// No description provided for @expenseTransport.
  ///
  /// In it, this message translates to:
  /// **'Trasporti'**
  String get expenseTransport;

  /// No description provided for @expenseFood.
  ///
  /// In it, this message translates to:
  /// **'Cibo'**
  String get expenseFood;

  /// No description provided for @expenseTickets.
  ///
  /// In it, this message translates to:
  /// **'Biglietti e visite'**
  String get expenseTickets;

  /// No description provided for @expenseShopping.
  ///
  /// In it, this message translates to:
  /// **'Acquisti'**
  String get expenseShopping;

  /// No description provided for @expenseOther.
  ///
  /// In it, this message translates to:
  /// **'Altro'**
  String get expenseOther;

  /// No description provided for @tripsTitle.
  ///
  /// In it, this message translates to:
  /// **'I tuoi viaggi'**
  String get tripsTitle;

  /// No description provided for @tripsNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo viaggio'**
  String get tripsNew;

  /// No description provided for @tripsEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessun viaggio in programma'**
  String get tripsEmptyTitle;

  /// No description provided for @tripsEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Crea un viaggio con le date: le giornate si preparano da sole, poi aggiungi le tappe dai tuoi luoghi.'**
  String get tripsEmptyBody;

  /// No description provided for @tripsDays.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 giornata} other{{count} giornate}}'**
  String tripsDays(int count);

  /// No description provided for @tripsStops.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 tappa} other{{count} tappe}}'**
  String tripsStops(int count);

  /// No description provided for @tripsMembers.
  ///
  /// In it, this message translates to:
  /// **'{count} partecipanti'**
  String tripsMembers(int count);

  /// No description provided for @tripsAvailableOffline.
  ///
  /// In it, this message translates to:
  /// **'Disponibile offline'**
  String get tripsAvailableOffline;

  /// No description provided for @tripsSharedEdit.
  ///
  /// In it, this message translates to:
  /// **'Condiviso con te, puoi modificarlo'**
  String get tripsSharedEdit;

  /// No description provided for @tripsSharedView.
  ///
  /// In it, this message translates to:
  /// **'Condiviso con te in sola lettura'**
  String get tripsSharedView;

  /// No description provided for @tripFormDatesHelp.
  ///
  /// In it, this message translates to:
  /// **'Date del viaggio'**
  String get tripFormDatesHelp;

  /// No description provided for @tripFormConfirm.
  ///
  /// In it, this message translates to:
  /// **'Conferma'**
  String get tripFormConfirm;

  /// No description provided for @tripFormNameRequired.
  ///
  /// In it, this message translates to:
  /// **'Dai un nome al viaggio.'**
  String get tripFormNameRequired;

  /// No description provided for @tripFormDatesRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli le date di inizio e fine.'**
  String get tripFormDatesRequired;

  /// No description provided for @tripFormEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica viaggio'**
  String get tripFormEditTitle;

  /// No description provided for @tripFormNameHint.
  ///
  /// In it, this message translates to:
  /// **'Es. Roma in primavera'**
  String get tripFormNameHint;

  /// No description provided for @tripFormDates.
  ///
  /// In it, this message translates to:
  /// **'Date'**
  String get tripFormDates;

  /// No description provided for @tripFormDaysHint.
  ///
  /// In it, this message translates to:
  /// **'Si crea una giornata per ogni data.'**
  String get tripFormDaysHint;

  /// No description provided for @tripFormEditDays.
  ///
  /// In it, this message translates to:
  /// **'{count} giornate. Se sposti l’inizio, le giornate si spostano insieme alle loro tappe.'**
  String tripFormEditDays(int count);

  /// No description provided for @tripFormNewDays.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Verrà creata 1 giornata.} other{Verranno create {count} giornate.}}'**
  String tripFormNewDays(int count);

  /// No description provided for @tripFormCreate.
  ///
  /// In it, this message translates to:
  /// **'Crea viaggio'**
  String get tripFormCreate;

  /// No description provided for @tripShortenTitle.
  ///
  /// In it, this message translates to:
  /// **'Accorciare il viaggio?'**
  String get tripShortenTitle;

  /// No description provided for @tripShortenDays.
  ///
  /// In it, this message translates to:
  /// **'Con le nuove date si tolgono le giornate del {dates}.'**
  String tripShortenDays(String dates);

  /// No description provided for @tripShortenLost.
  ///
  /// In it, this message translates to:
  /// **'Si eliminano:'**
  String get tripShortenLost;

  /// No description provided for @tripShortenDiary.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 voce del diario} other{{count} voci del diario}}'**
  String tripShortenDiary(int count);

  /// No description provided for @tripShortenNotes.
  ///
  /// In it, this message translates to:
  /// **'titolo e note della giornata'**
  String get tripShortenNotes;

  /// No description provided for @tripShortenLodgings.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 pernottamento} other{{count} pernottamenti}}'**
  String tripShortenLodgings(int count);

  /// No description provided for @tripShortenTransfers.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 spostamento} other{{count} spostamenti}}'**
  String tripShortenTransfers(int count);

  /// No description provided for @tripShortenUnlinked.
  ///
  /// In it, this message translates to:
  /// **'Restano nel viaggio, senza giornata:'**
  String get tripShortenUnlinked;

  /// No description provided for @tripShortenExpenses.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 spesa} other{{count} spese}}'**
  String tripShortenExpenses(int count);

  /// No description provided for @tripShortenDocuments.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 documento} other{{count} documenti}}'**
  String tripShortenDocuments(int count);

  /// No description provided for @tripShortenProposals.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 proposta} other{{count} proposte}}'**
  String tripShortenProposals(int count);

  /// No description provided for @tripShortenHint.
  ///
  /// In it, this message translates to:
  /// **'Per tenerli, annulla e spostali prima in una giornata che resta.'**
  String get tripShortenHint;

  /// No description provided for @tripShortenConfirm.
  ///
  /// In it, this message translates to:
  /// **'Accorcia'**
  String get tripShortenConfirm;

  /// No description provided for @membersTitle.
  ///
  /// In it, this message translates to:
  /// **'Partecipanti'**
  String get membersTitle;

  /// No description provided for @membersIntro.
  ///
  /// In it, this message translates to:
  /// **'Chi partecipa vede il viaggio. Chi può modificare aggiunge e sposta le tappe; il proprietario gestisce anche i partecipanti.'**
  String get membersIntro;

  /// No description provided for @membersAddPerson.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi una persona'**
  String get membersAddPerson;

  /// No description provided for @membersNeedsAccount.
  ///
  /// In it, this message translates to:
  /// **'Deve avere già un account: gli account li crea l’amministratore.'**
  String get membersNeedsAccount;

  /// No description provided for @membersAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi'**
  String get membersAdd;

  /// No description provided for @membersYou.
  ///
  /// In it, this message translates to:
  /// **'{name} (tu)'**
  String membersYou(String name);

  /// No description provided for @membersChangeRole.
  ///
  /// In it, this message translates to:
  /// **'Cambia ruolo di {name}'**
  String membersChangeRole(String name);

  /// No description provided for @membersLeave.
  ///
  /// In it, this message translates to:
  /// **'Esci dal viaggio'**
  String get membersLeave;

  /// No description provided for @membersRemove.
  ///
  /// In it, this message translates to:
  /// **'Rimuovi dal viaggio'**
  String get membersRemove;

  /// No description provided for @membersLeaveShort.
  ///
  /// In it, this message translates to:
  /// **'Esci'**
  String get membersLeaveShort;

  /// No description provided for @tripSomeoneElse.
  ///
  /// In it, this message translates to:
  /// **'Un altro partecipante'**
  String get tripSomeoneElse;

  /// No description provided for @tripUpdatedBy.
  ///
  /// In it, this message translates to:
  /// **'{name} ha aggiornato il viaggio'**
  String tripUpdatedBy(String name);

  /// No description provided for @tripDeletedTitle.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio è stato eliminato'**
  String get tripDeletedTitle;

  /// No description provided for @tripRevokedTitle.
  ///
  /// In it, this message translates to:
  /// **'Non partecipi più a questo viaggio'**
  String get tripRevokedTitle;

  /// No description provided for @tripDeletedBody.
  ///
  /// In it, this message translates to:
  /// **'Un proprietario ha eliminato il viaggio con tutte le giornate e le tappe.'**
  String get tripDeletedBody;

  /// No description provided for @tripRevokedBody.
  ///
  /// In it, this message translates to:
  /// **'Un proprietario ti ha tolto dai partecipanti: il viaggio non è più visibile per te.'**
  String get tripRevokedBody;

  /// No description provided for @tripBackToTrips.
  ///
  /// In it, this message translates to:
  /// **'Torna ai viaggi'**
  String get tripBackToTrips;

  /// No description provided for @tripDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare il viaggio?'**
  String get tripDeleteTitle;

  /// No description provided for @tripDeleteBody.
  ///
  /// In it, this message translates to:
  /// **'“{name}” verrà eliminato con tutte le giornate e le tappe, anche per gli altri partecipanti.'**
  String tripDeleteBody(String name);

  /// No description provided for @tripDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina viaggio'**
  String get tripDelete;

  /// No description provided for @tripShowStops.
  ///
  /// In it, this message translates to:
  /// **'Tappe'**
  String get tripShowStops;

  /// No description provided for @tripShowMap.
  ///
  /// In it, this message translates to:
  /// **'Mappa'**
  String get tripShowMap;

  /// No description provided for @tripSectionPlan.
  ///
  /// In it, this message translates to:
  /// **'Programma'**
  String get tripSectionPlan;

  /// No description provided for @tripSectionBudget.
  ///
  /// In it, this message translates to:
  /// **'Spese'**
  String get tripSectionBudget;

  /// No description provided for @tripSectionDocuments.
  ///
  /// In it, this message translates to:
  /// **'Documenti'**
  String get tripSectionDocuments;

  /// No description provided for @tripSectionPhotos.
  ///
  /// In it, this message translates to:
  /// **'Foto'**
  String get tripSectionPhotos;

  /// No description provided for @photosOffTitle.
  ///
  /// In it, this message translates to:
  /// **'Foto non attive'**
  String get photosOffTitle;

  /// No description provided for @photosOffBody.
  ///
  /// In it, this message translates to:
  /// **'Questo server non è collegato a Immich: chi lo gestisce può attivarlo seguendo la guida.'**
  String get photosOffBody;

  /// No description provided for @photosLoadFailed.
  ///
  /// In it, this message translates to:
  /// **'Non riesco a caricare le foto.'**
  String get photosLoadFailed;

  /// No description provided for @photosEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Ancora nessuna foto'**
  String get photosEmptyTitle;

  /// No description provided for @photosEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi le foto del viaggio: finiscono in un album Immich condiviso con i partecipanti e qui si ordinano per giornata e tappa.'**
  String get photosEmptyBody;

  /// No description provided for @photosAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi foto'**
  String get photosAdd;

  /// No description provided for @photosUploading.
  ///
  /// In it, this message translates to:
  /// **'Caricamento {done} di {total}…'**
  String photosUploading(int done, int total);

  /// No description provided for @photosUploaded.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{Nessuna foto caricata} =1{1 foto caricata} other{{count} foto caricate}}'**
  String photosUploaded(int count);

  /// No description provided for @photosTooLarge.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 file supera} other{{count} file superano}} i {mb} MB e non {count, plural, =1{è stato caricato} other{sono stati caricati}}.'**
  String photosTooLarge(int count, int mb);

  /// No description provided for @videosTooLarge.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 video supera} other{{count} video superano}} i {mb} MB e non {count, plural, =1{è stato caricato} other{sono stati caricati}}.'**
  String videosTooLarge(int count, int mb);

  /// No description provided for @photosOpenImmich.
  ///
  /// In it, this message translates to:
  /// **'Apri in Immich'**
  String get photosOpenImmich;

  /// No description provided for @photosCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 foto} other{{count} foto}}'**
  String photosCount(int count);

  /// No description provided for @photosHint.
  ///
  /// In it, this message translates to:
  /// **'Con l’app Immich puoi anche aggiungere le foto direttamente all’album condiviso: luogo e ora restano quelli dello scatto.'**
  String get photosHint;

  /// No description provided for @photosElsewhere.
  ///
  /// In it, this message translates to:
  /// **'Durante la giornata'**
  String get photosElsewhere;

  /// No description provided for @photosOutside.
  ///
  /// In it, this message translates to:
  /// **'Fuori dalle date del viaggio'**
  String get photosOutside;

  /// No description provided for @photosByDay.
  ///
  /// In it, this message translates to:
  /// **'Per giornata'**
  String get photosByDay;

  /// No description provided for @photosByPerson.
  ///
  /// In it, this message translates to:
  /// **'Per persona'**
  String get photosByPerson;

  /// No description provided for @photosUnknownPerson.
  ///
  /// In it, this message translates to:
  /// **'Altre foto'**
  String get photosUnknownPerson;

  /// No description provided for @photosDerivedLocation.
  ///
  /// In it, this message translates to:
  /// **'posizione della tappa'**
  String get photosDerivedLocation;

  /// No description provided for @photosGroupingReadOnly.
  ///
  /// In it, this message translates to:
  /// **'Lo sceglie chi può modificare il viaggio'**
  String get photosGroupingReadOnly;

  /// No description provided for @photosOpenOriginal.
  ///
  /// In it, this message translates to:
  /// **'Apri l’originale'**
  String get photosOpenOriginal;

  /// No description provided for @photosPlayVideo.
  ///
  /// In it, this message translates to:
  /// **'Guarda il video'**
  String get photosPlayVideo;

  /// No description provided for @tripSectionDocumentsCount.
  ///
  /// In it, this message translates to:
  /// **'Documenti ({count})'**
  String tripSectionDocumentsCount(int count);

  /// No description provided for @tripSavedToday.
  ///
  /// In it, this message translates to:
  /// **'Dati delle {time}'**
  String tripSavedToday(String time);

  /// No description provided for @tripSavedOn.
  ///
  /// In it, this message translates to:
  /// **'Dati di {date}, {time}'**
  String tripSavedOn(String date, String time);

  /// No description provided for @tripMoreActions.
  ///
  /// In it, this message translates to:
  /// **'Altre azioni'**
  String get tripMoreActions;

  /// No description provided for @tripMenuEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica nome e date'**
  String get tripMenuEdit;

  /// No description provided for @tripMenuLodgings.
  ///
  /// In it, this message translates to:
  /// **'Pernottamenti'**
  String get tripMenuLodgings;

  /// No description provided for @tripMenuOfflineMap.
  ///
  /// In it, this message translates to:
  /// **'Mappa offline'**
  String get tripMenuOfflineMap;

  /// No description provided for @tripMenuExport.
  ///
  /// In it, this message translates to:
  /// **'Esporta'**
  String get tripMenuExport;

  /// No description provided for @tripMenuCopy.
  ///
  /// In it, this message translates to:
  /// **'Duplica'**
  String get tripMenuCopy;

  /// No description provided for @copyTripTitle.
  ///
  /// In it, this message translates to:
  /// **'Duplica il viaggio'**
  String get copyTripTitle;

  /// No description provided for @copyTripIntro.
  ///
  /// In it, this message translates to:
  /// **'Un nuovo viaggio con le stesse giornate, tappe e pernottamenti, a partire da un’altra data. Partecipanti, spese e documenti non vengono copiati.'**
  String get copyTripIntro;

  /// No description provided for @copyTripDefaultName.
  ///
  /// In it, this message translates to:
  /// **'Copia di {name}'**
  String copyTripDefaultName(String name);

  /// No description provided for @copyTripStart.
  ///
  /// In it, this message translates to:
  /// **'Data di inizio'**
  String get copyTripStart;

  /// No description provided for @copyTripStartRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli da quando inizia la copia.'**
  String get copyTripStartRequired;

  /// No description provided for @copyTripSubmit.
  ///
  /// In it, this message translates to:
  /// **'Duplica'**
  String get copyTripSubmit;

  /// No description provided for @copyTripDone.
  ///
  /// In it, this message translates to:
  /// **'Creato «{name}»'**
  String copyTripDone(String name);

  /// No description provided for @dayCopy.
  ///
  /// In it, this message translates to:
  /// **'Copia la giornata'**
  String get dayCopy;

  /// No description provided for @dayNumber.
  ///
  /// In it, this message translates to:
  /// **'Giorno {day}'**
  String dayNumber(int day);

  /// No description provided for @copyDayTitle.
  ///
  /// In it, this message translates to:
  /// **'Copia la giornata'**
  String get copyDayTitle;

  /// No description provided for @copyDayIntro.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{La tappa viene aggiunta} other{Le {count} tappe vengono aggiunte}} in fondo alla giornata scelta, con le tratte e gli orari fissati.'**
  String copyDayIntro(int count);

  /// No description provided for @copyDayTrip.
  ///
  /// In it, this message translates to:
  /// **'Viaggio'**
  String get copyDayTrip;

  /// No description provided for @copyDayDay.
  ///
  /// In it, this message translates to:
  /// **'Giornata'**
  String get copyDayDay;

  /// No description provided for @copyDayAppendHint.
  ///
  /// In it, this message translates to:
  /// **'Se la giornata è vuota prende anche titolo, note, ora di partenza e mezzo.'**
  String get copyDayAppendHint;

  /// No description provided for @copyDayNoTrips.
  ///
  /// In it, this message translates to:
  /// **'Non hai viaggi che puoi modificare: duplica il viaggio per averne uno tuo.'**
  String get copyDayNoTrips;

  /// No description provided for @copyDayLoadFailed.
  ///
  /// In it, this message translates to:
  /// **'Non riesco a caricare le giornate di questo viaggio.'**
  String get copyDayLoadFailed;

  /// No description provided for @copyDaySubmit.
  ///
  /// In it, this message translates to:
  /// **'Copia'**
  String get copyDaySubmit;

  /// No description provided for @copyDayDone.
  ///
  /// In it, this message translates to:
  /// **'Tappe copiate nel giorno {day}'**
  String copyDayDone(int day);

  /// No description provided for @copyDayDoneOther.
  ///
  /// In it, this message translates to:
  /// **'Tappe copiate nel giorno {day} di «{name}»'**
  String copyDayDoneOther(int day, String name);

  /// No description provided for @exportTitle.
  ///
  /// In it, this message translates to:
  /// **'Esporta il viaggio'**
  String get exportTitle;

  /// No description provided for @exportPdf.
  ///
  /// In it, this message translates to:
  /// **'Programma in PDF'**
  String get exportPdf;

  /// No description provided for @exportPdfHint.
  ///
  /// In it, this message translates to:
  /// **'Giornate, orari, tratte e pernottamenti, da stampare o tenere sul telefono'**
  String get exportPdfHint;

  /// No description provided for @exportCalendar.
  ///
  /// In it, this message translates to:
  /// **'Calendario (.ics)'**
  String get exportCalendar;

  /// No description provided for @exportCalendarHint.
  ///
  /// In it, this message translates to:
  /// **'Tappe e pernottamenti in Google Calendar, Outlook, Apple Calendar…'**
  String get exportCalendarHint;

  /// No description provided for @exportGpx.
  ///
  /// In it, this message translates to:
  /// **'Tracce GPX'**
  String get exportGpx;

  /// No description provided for @exportGpxHint.
  ///
  /// In it, this message translates to:
  /// **'Percorsi e tappe per OsmAnd, Organic Maps, Komoot…'**
  String get exportGpxHint;

  /// No description provided for @exportNote.
  ///
  /// In it, this message translates to:
  /// **'Il file riflette il viaggio di adesso: dopo una modifica va esportato di nuovo.'**
  String get exportNote;

  /// No description provided for @exportOffline.
  ///
  /// In it, this message translates to:
  /// **'Per esportare serve la connessione.'**
  String get exportOffline;

  /// No description provided for @exportFailed.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile aprire il file esportato.'**
  String get exportFailed;

  /// No description provided for @tripReadOnly.
  ///
  /// In it, this message translates to:
  /// **'Sola lettura'**
  String get tripReadOnly;

  /// No description provided for @tripSavedCopyHint.
  ///
  /// In it, this message translates to:
  /// **'Copia salvata sul dispositivo: le modifiche degli altri arriveranno al ritorno della rete.'**
  String get tripSavedCopyHint;

  /// No description provided for @tripLodgingsSet.
  ///
  /// In it, this message translates to:
  /// **'Indica dove dormi'**
  String get tripLodgingsSet;

  /// No description provided for @tripLodgingsManage.
  ///
  /// In it, this message translates to:
  /// **'Gestisci'**
  String get tripLodgingsManage;

  /// No description provided for @tripLodgingsSeeAll.
  ///
  /// In it, this message translates to:
  /// **'Vedi tutti'**
  String get tripLodgingsSeeAll;

  /// No description provided for @tripNoStops.
  ///
  /// In it, this message translates to:
  /// **'Nessuna tappa'**
  String get tripNoStops;

  /// No description provided for @tripMapEmpty.
  ///
  /// In it, this message translates to:
  /// **'Le tappe della giornata compariranno qui, con i percorsi tra l’una e l’altra.'**
  String get tripMapEmpty;

  /// No description provided for @offlineToSendShort.
  ///
  /// In it, this message translates to:
  /// **'{count} da inviare'**
  String offlineToSendShort(int count);

  /// No description provided for @offlineToSend.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 modifica da inviare} other{{count} modifiche da inviare}}'**
  String offlineToSend(int count);

  /// No description provided for @offlineBarShort.
  ///
  /// In it, this message translates to:
  /// **'Sei offline'**
  String get offlineBarShort;

  /// No description provided for @offlineBar.
  ///
  /// In it, this message translates to:
  /// **'Sei offline. Stai usando i dati salvati sul dispositivo; le modifiche ai dettagli di tappe e giornate partono al ritorno della rete.'**
  String get offlineBar;

  /// No description provided for @offlineSendingShort.
  ///
  /// In it, this message translates to:
  /// **'Invio delle modifiche…'**
  String get offlineSendingShort;

  /// No description provided for @offlineSending.
  ///
  /// In it, this message translates to:
  /// **'Invio delle modifiche fatte offline…'**
  String get offlineSending;

  /// No description provided for @offlineServerUnreachable.
  ///
  /// In it, this message translates to:
  /// **'Il server non è ancora raggiungibile.'**
  String get offlineServerUnreachable;

  /// No description provided for @offlineSent.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Inviata la modifica fatta offline} other{Inviate {count} modifiche fatte offline}}'**
  String offlineSent(int count);

  /// No description provided for @offlineRejectedTitle.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Una modifica fatta offline non è stata applicata} other{{count} modifiche fatte offline non sono state applicate}}'**
  String offlineRejectedTitle(int count);

  /// No description provided for @offlineOthersSent.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Un’altra è stata inviata.} other{Le altre {count} sono state inviate.}}'**
  String offlineOthersSent(int count);

  /// No description provided for @offlineRejectedHint.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio mostra ora i dati aggiornati: puoi rifare le modifiche se servono ancora.'**
  String get offlineRejectedHint;

  /// No description provided for @commonGotIt.
  ///
  /// In it, this message translates to:
  /// **'Ho capito'**
  String get commonGotIt;

  /// No description provided for @liveInTrip.
  ///
  /// In it, this message translates to:
  /// **'{name} è nel viaggio'**
  String liveInTrip(String name);

  /// No description provided for @liveViewingDay.
  ///
  /// In it, this message translates to:
  /// **'{name} sta guardando il giorno {day} ({date})'**
  String liveViewingDay(String name, int day, String date);

  /// No description provided for @liveNotConnected.
  ///
  /// In it, this message translates to:
  /// **'{name} · non collegato'**
  String liveNotConnected(String name);

  /// No description provided for @liveReconnecting.
  ///
  /// In it, this message translates to:
  /// **'Riconnessione…'**
  String get liveReconnecting;

  /// No description provided for @liveOffHint.
  ///
  /// In it, this message translates to:
  /// **'Le modifiche degli altri compariranno quando la connessione torna. Le tue vengono salvate come sempre.'**
  String get liveOffHint;

  /// No description provided for @liveOff.
  ///
  /// In it, this message translates to:
  /// **'Aggiornamenti dal vivo non attivi'**
  String get liveOff;

  /// No description provided for @offlineMapInterrupted.
  ///
  /// In it, this message translates to:
  /// **'Scaricamento interrotto. Controlla la connessione e riprova.'**
  String get offlineMapInterrupted;

  /// No description provided for @omPreparing.
  ///
  /// In it, this message translates to:
  /// **'Preparazione dello scaricamento…'**
  String get omPreparing;

  /// No description provided for @omDownloading.
  ///
  /// In it, this message translates to:
  /// **'Scaricamento della mappa'**
  String get omDownloading;

  /// No description provided for @omProgress.
  ///
  /// In it, this message translates to:
  /// **'{done} di {total}'**
  String omProgress(String done, String total);

  /// No description provided for @omCanClose.
  ///
  /// In it, this message translates to:
  /// **'Puoi chiudere questa finestra: lo scaricamento continua.'**
  String get omCanClose;

  /// No description provided for @omCancelDownload.
  ///
  /// In it, this message translates to:
  /// **'Annulla scaricamento'**
  String get omCancelDownload;

  /// No description provided for @omDownloadedAt.
  ///
  /// In it, this message translates to:
  /// **'Scaricata {date} alle {time}'**
  String omDownloadedAt(String date, String time);

  /// No description provided for @omOnDevice.
  ///
  /// In it, this message translates to:
  /// **'{size} sul dispositivo'**
  String omOnDevice(String size);

  /// No description provided for @omStale.
  ///
  /// In it, this message translates to:
  /// **'Hai aggiunto luoghi dopo lo scaricamento: aggiorna la mappa per vederli anche senza rete.'**
  String get omStale;

  /// No description provided for @omCoverage.
  ///
  /// In it, this message translates to:
  /// **'Tappe, alloggi e le vie intorno si vedono anche senza rete; il resto della zona con meno dettagli.'**
  String get omCoverage;

  /// No description provided for @omUpdate.
  ///
  /// In it, this message translates to:
  /// **'Aggiorna'**
  String get omUpdate;

  /// No description provided for @omIntro.
  ///
  /// In it, this message translates to:
  /// **'Scarica sul telefono la mappa dei luoghi del viaggio, per consultarla anche senza rete: le vie intorno a tappe e alloggi e, con meno dettagli, il resto della zona.'**
  String get omIntro;

  /// No description provided for @omNoPlaces.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi tappe o alloggi per scaricare la mappa della loro zona.'**
  String get omNoPlaces;

  /// No description provided for @omNeedsConnection.
  ///
  /// In it, this message translates to:
  /// **'Serve la connessione per scaricare la mappa.'**
  String get omNeedsConnection;

  /// No description provided for @omComputing.
  ///
  /// In it, this message translates to:
  /// **'Calcolo della dimensione…'**
  String get omComputing;

  /// No description provided for @omSize.
  ///
  /// In it, this message translates to:
  /// **'Occupa circa {size}.'**
  String omSize(String size);

  /// No description provided for @omDownload.
  ///
  /// In it, this message translates to:
  /// **'Scarica'**
  String get omDownload;

  /// No description provided for @routeGone.
  ///
  /// In it, this message translates to:
  /// **'Questa tratta non esiste più.'**
  String get routeGone;

  /// No description provided for @routeMaxWaypoints.
  ///
  /// In it, this message translates to:
  /// **'Al massimo {count} punti di passaggio per tratta.'**
  String routeMaxWaypoints(int count);

  /// No description provided for @routeRemovePoint.
  ///
  /// In it, this message translates to:
  /// **'Togli questo punto'**
  String get routeRemovePoint;

  /// No description provided for @routeEstimateSuffix.
  ///
  /// In it, this message translates to:
  /// **' (stima)'**
  String get routeEstimateSuffix;

  /// No description provided for @routeTapToAdd.
  ///
  /// In it, this message translates to:
  /// **'Tocca la mappa nei punti da cui vuoi passare: il percorso si ricalcola.'**
  String get routeTapToAdd;

  /// No description provided for @routeTapToEdit.
  ///
  /// In it, this message translates to:
  /// **'Tocca un punto bianco per toglierlo, o la mappa per aggiungerne un altro (al massimo {count}).'**
  String routeTapToEdit(int count);

  /// No description provided for @routeClearAll.
  ///
  /// In it, this message translates to:
  /// **'Togli tutti i punti'**
  String get routeClearAll;

  /// No description provided for @commonDone.
  ///
  /// In it, this message translates to:
  /// **'Fatto'**
  String get commonDone;

  /// No description provided for @routeTitle.
  ///
  /// In it, this message translates to:
  /// **'Strade per {name}'**
  String routeTitle(String name);

  /// No description provided for @addStopTitle.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi tappa'**
  String get addStopTitle;

  /// No description provided for @addStopUsed.
  ///
  /// In it, this message translates to:
  /// **'Già in questa giornata'**
  String get addStopUsed;

  /// No description provided for @addStopMine.
  ///
  /// In it, this message translates to:
  /// **'I miei luoghi'**
  String get addStopMine;

  /// No description provided for @addStopSearchNew.
  ///
  /// In it, this message translates to:
  /// **'Cerca nuovi'**
  String get addStopSearchNew;

  /// No description provided for @addStopFilterHint.
  ///
  /// In it, this message translates to:
  /// **'Filtra per nome o indirizzo'**
  String get addStopFilterHint;

  /// No description provided for @addStopSearchHint.
  ///
  /// In it, this message translates to:
  /// **'Es. Colosseo, Trastevere, Via del Corso'**
  String get addStopSearchHint;

  /// No description provided for @addStopNoSaved.
  ///
  /// In it, this message translates to:
  /// **'Non hai ancora luoghi salvati. Passa a “Cerca nuovi” per trovarne uno su OpenStreetMap.'**
  String get addStopNoSaved;

  /// No description provided for @addStopNoMatch.
  ///
  /// In it, this message translates to:
  /// **'Nessun luogo salvato corrisponde. Prova con “Cerca nuovi”.'**
  String get addStopNoMatch;

  /// No description provided for @addStopTypeMore.
  ///
  /// In it, this message translates to:
  /// **'Scrivi almeno due lettere: il luogo scelto viene salvato anche tra i tuoi luoghi.'**
  String get addStopTypeMore;

  /// No description provided for @addStopNoResults.
  ///
  /// In it, this message translates to:
  /// **'Nessun risultato. Prova con un altro nome o aggiungi la città.'**
  String get addStopNoResults;

  /// No description provided for @stopMoved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” spostata a {date}.'**
  String stopMoved(String name, String date);

  /// No description provided for @stopRemoved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” rimossa dalla giornata.'**
  String stopRemoved(String name);

  /// No description provided for @dayFreeTitle.
  ///
  /// In it, this message translates to:
  /// **'Giornata libera'**
  String get dayFreeTitle;

  /// No description provided for @dayFreeBodyEdit.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi le tappe dai tuoi luoghi salvati o cercandole su OpenStreetMap: gli orari si calcolano da soli.'**
  String get dayFreeBodyEdit;

  /// No description provided for @dayFreeBody.
  ///
  /// In it, this message translates to:
  /// **'Non ci sono ancora tappe in questa giornata.'**
  String get dayFreeBody;

  /// No description provided for @dayHeading.
  ///
  /// In it, this message translates to:
  /// **'Giorno {day}, {date}'**
  String dayHeading(int day, String date);

  /// No description provided for @dayUntitled.
  ///
  /// In it, this message translates to:
  /// **'Giornata senza titolo'**
  String get dayUntitled;

  /// No description provided for @dayEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica giornata'**
  String get dayEdit;

  /// No description provided for @dayStartsAt.
  ///
  /// In it, this message translates to:
  /// **'Partenza {time}'**
  String dayStartsAt(String time);

  /// No description provided for @dayDefaultMode.
  ///
  /// In it, this message translates to:
  /// **'Di base {mode}'**
  String dayDefaultMode(String mode);

  /// No description provided for @dayExpectedEnd.
  ///
  /// In it, this message translates to:
  /// **'Fine prevista {time}'**
  String dayExpectedEnd(String time);

  /// No description provided for @dayExpectedArrival.
  ///
  /// In it, this message translates to:
  /// **'Arrivo previsto {time}'**
  String dayExpectedArrival(String time);

  /// No description provided for @nextDaySuffix.
  ///
  /// In it, this message translates to:
  /// **'{days, plural, =1{ (giorno dopo)} other{ (dopo {days} giorni)}}'**
  String nextDaySuffix(int days);

  /// No description provided for @dayTravelTime.
  ///
  /// In it, this message translates to:
  /// **'{duration} in movimento'**
  String dayTravelTime(String duration);

  /// No description provided for @dayEstimatedSuffix.
  ///
  /// In it, this message translates to:
  /// **' (stimati)'**
  String get dayEstimatedSuffix;

  /// No description provided for @dayPartlyEstimatedSuffix.
  ///
  /// In it, this message translates to:
  /// **' (in parte stimati)'**
  String get dayPartlyEstimatedSuffix;

  /// No description provided for @dayLate.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 orario non rispettato} other{{count} orari non rispettati}}'**
  String dayLate(int count);

  /// No description provided for @dayClosed.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 tappa fuori orario di apertura} other{{count} tappe fuori orario di apertura}}'**
  String dayClosed(int count);

  /// No description provided for @weatherClear.
  ///
  /// In it, this message translates to:
  /// **'Sereno'**
  String get weatherClear;

  /// No description provided for @weatherPartlyCloudy.
  ///
  /// In it, this message translates to:
  /// **'Poco nuvoloso'**
  String get weatherPartlyCloudy;

  /// No description provided for @weatherCloudy.
  ///
  /// In it, this message translates to:
  /// **'Nuvoloso'**
  String get weatherCloudy;

  /// No description provided for @weatherFog.
  ///
  /// In it, this message translates to:
  /// **'Nebbia'**
  String get weatherFog;

  /// No description provided for @weatherDrizzle.
  ///
  /// In it, this message translates to:
  /// **'Pioviggine'**
  String get weatherDrizzle;

  /// No description provided for @weatherRain.
  ///
  /// In it, this message translates to:
  /// **'Pioggia'**
  String get weatherRain;

  /// No description provided for @weatherShowers.
  ///
  /// In it, this message translates to:
  /// **'Rovesci'**
  String get weatherShowers;

  /// No description provided for @weatherSnow.
  ///
  /// In it, this message translates to:
  /// **'Neve'**
  String get weatherSnow;

  /// No description provided for @weatherThunderstorm.
  ///
  /// In it, this message translates to:
  /// **'Temporale'**
  String get weatherThunderstorm;

  /// No description provided for @weatherRainChance.
  ///
  /// In it, this message translates to:
  /// **'pioggia {percent}%'**
  String weatherRainChance(int percent);

  /// No description provided for @weatherAt.
  ///
  /// In it, this message translates to:
  /// **'Previsione per {place}'**
  String weatherAt(String place);

  /// No description provided for @weatherSource.
  ///
  /// In it, this message translates to:
  /// **'Meteo: {source}'**
  String weatherSource(String source);

  /// No description provided for @weatherOutdoor.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Pioggia probabile: valuta di spostare la tappa all’aperto} other{Pioggia probabile: valuta di spostare le {count} tappe all’aperto}}'**
  String weatherOutdoor(int count);

  /// No description provided for @dayOptimize.
  ///
  /// In it, this message translates to:
  /// **'Ottimizza l’ordine'**
  String get dayOptimize;

  /// No description provided for @anchorSuggested.
  ///
  /// In it, this message translates to:
  /// **'Consigliato dai pernottamenti'**
  String get anchorSuggested;

  /// No description provided for @anchorLodging.
  ///
  /// In it, this message translates to:
  /// **'Pernottamento scelto'**
  String get anchorLodging;

  /// No description provided for @anchorPoint.
  ///
  /// In it, this message translates to:
  /// **'Punto scelto'**
  String get anchorPoint;

  /// No description provided for @anchorStart.
  ///
  /// In it, this message translates to:
  /// **'Partenza'**
  String get anchorStart;

  /// No description provided for @anchorEnd.
  ///
  /// In it, this message translates to:
  /// **'Arrivo'**
  String get anchorEnd;

  /// No description provided for @stopAt.
  ///
  /// In it, this message translates to:
  /// **'Alle {time}'**
  String stopAt(String time);

  /// No description provided for @stopLate.
  ///
  /// In it, this message translates to:
  /// **'Arrivo {duration} dopo l’orario fissato'**
  String stopLate(String duration);

  /// No description provided for @stopWait.
  ///
  /// In it, this message translates to:
  /// **'{duration} liberi prima di questa tappa'**
  String stopWait(String duration);

  /// No description provided for @stopActions.
  ///
  /// In it, this message translates to:
  /// **'Azioni sulla tappa'**
  String get stopActions;

  /// No description provided for @stopEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica'**
  String get stopEdit;

  /// No description provided for @stopMove.
  ///
  /// In it, this message translates to:
  /// **'Sposta in un’altra giornata'**
  String get stopMove;

  /// No description provided for @stopRemove.
  ///
  /// In it, this message translates to:
  /// **'Rimuovi dalla giornata'**
  String get stopRemove;

  /// No description provided for @dragToReorder.
  ///
  /// In it, this message translates to:
  /// **'Trascina per riordinare'**
  String get dragToReorder;

  /// No description provided for @openingHoursSuffix.
  ///
  /// In it, this message translates to:
  /// **' (orari del giorno: {hours})'**
  String openingHoursSuffix(String hours);

  /// No description provided for @openingBefore.
  ///
  /// In it, this message translates to:
  /// **'Si arriva prima dell’apertura: apre alle {time}'**
  String openingBefore(String time);

  /// No description provided for @openingClosesDuring.
  ///
  /// In it, this message translates to:
  /// **'Chiude alle {time}, prima della fine della visita'**
  String openingClosesDuring(String time);

  /// No description provided for @openingAfter.
  ///
  /// In it, this message translates to:
  /// **'Si arriva dopo la chiusura'**
  String get openingAfter;

  /// No description provided for @estimateDisabled.
  ///
  /// In it, this message translates to:
  /// **'Il calcolo dei percorsi non è attivo sul server: tempo stimato sulla distanza in linea d’aria.'**
  String get estimateDisabled;

  /// No description provided for @estimateUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Il servizio dei percorsi non risponde: tempo stimato sulla distanza in linea d’aria. Riapri più tardi per il percorso reale.'**
  String get estimateUnavailable;

  /// No description provided for @estimateNoRoute.
  ///
  /// In it, this message translates to:
  /// **'Nessun percorso trovato con questo mezzo: tempo stimato sulla distanza in linea d’aria.'**
  String get estimateNoRoute;

  /// No description provided for @estimatePending.
  ///
  /// In it, this message translates to:
  /// **'Percorso in calcolo: per ora un tempo stimato sulla distanza in linea d’aria.'**
  String get estimatePending;

  /// No description provided for @estimate.
  ///
  /// In it, this message translates to:
  /// **'stima'**
  String get estimate;

  /// No description provided for @legIndicativeTimes.
  ///
  /// In it, this message translates to:
  /// **'Orari indicativi'**
  String get legIndicativeTimes;

  /// No description provided for @legDepartArrive.
  ///
  /// In it, this message translates to:
  /// **'Partenza {departure}, arrivo {arrival}'**
  String legDepartArrive(String departure, String arrival);

  /// No description provided for @legUseDayMode.
  ///
  /// In it, this message translates to:
  /// **'Usa il mezzo della giornata ({mode})'**
  String legUseDayMode(String mode);

  /// No description provided for @legBeyondCalendar.
  ///
  /// In it, this message translates to:
  /// **'Orari indicativi: la data è oltre il calendario pubblicato dall’azienda, si usano le corse dello stesso giorno della settimana.'**
  String get legBeyondCalendar;

  /// No description provided for @legPickStreets.
  ///
  /// In it, this message translates to:
  /// **'Scegli le strade sulla mappa'**
  String get legPickStreets;

  /// No description provided for @legEditWaypoints.
  ///
  /// In it, this message translates to:
  /// **'Modifica i punti di passaggio ({count})'**
  String legEditWaypoints(int count);

  /// No description provided for @legRoute.
  ///
  /// In it, this message translates to:
  /// **'Percorso'**
  String get legRoute;

  /// No description provided for @legRoutes.
  ///
  /// In it, this message translates to:
  /// **'Percorsi possibili'**
  String get legRoutes;

  /// No description provided for @legHowToGetThere.
  ///
  /// In it, this message translates to:
  /// **'Come arrivare'**
  String get legHowToGetThere;

  /// No description provided for @legTransfers.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 cambio} other{{count} cambi}}'**
  String legTransfers(int count);

  /// No description provided for @legRecommended.
  ///
  /// In it, this message translates to:
  /// **'Percorso consigliato'**
  String get legRecommended;

  /// No description provided for @legAlternative.
  ///
  /// In it, this message translates to:
  /// **'Alternativa {n}'**
  String legAlternative(int n);

  /// No description provided for @stepWalkTo.
  ///
  /// In it, this message translates to:
  /// **'A piedi fino a {place}'**
  String stepWalkTo(String place);

  /// No description provided for @stepTowards.
  ///
  /// In it, this message translates to:
  /// **' verso {headsign}'**
  String stepTowards(String headsign);

  /// No description provided for @stepBoardAlight.
  ///
  /// In it, this message translates to:
  /// **'Sali a {from}, scendi a {to}'**
  String stepBoardAlight(String from, String to);

  /// No description provided for @stepStop.
  ///
  /// In it, this message translates to:
  /// **'fermata'**
  String get stepStop;

  /// No description provided for @optApplied.
  ///
  /// In it, this message translates to:
  /// **'Nuovo ordine applicato: orari e tratte sono stati ricalcolati.'**
  String get optApplied;

  /// No description provided for @optNoStops.
  ///
  /// In it, this message translates to:
  /// **'Questa giornata non ha tappe.'**
  String get optNoStops;

  /// No description provided for @optIntro.
  ///
  /// In it, this message translates to:
  /// **'L’ordine che riduce gli spostamenti {mode}, rispettando orari fissi e orari di apertura. Niente cambia finché non lo applichi.'**
  String optIntro(String mode);

  /// No description provided for @optStartFrom.
  ///
  /// In it, this message translates to:
  /// **'Parti da {name}'**
  String optStartFrom(String name);

  /// No description provided for @optArriveAt.
  ///
  /// In it, this message translates to:
  /// **'Arrivi a {name}'**
  String optArriveAt(String name);

  /// No description provided for @optFinishAt.
  ///
  /// In it, this message translates to:
  /// **'Finisci a {name}'**
  String optFinishAt(String name);

  /// No description provided for @optProposed.
  ///
  /// In it, this message translates to:
  /// **'Ordine proposto'**
  String get optProposed;

  /// No description provided for @optCurrent.
  ///
  /// In it, this message translates to:
  /// **'Ordine attuale'**
  String get optCurrent;

  /// No description provided for @optEstimated.
  ///
  /// In it, this message translates to:
  /// **'Tempi stimati sulla distanza in linea d’aria: il servizio dei percorsi non è disponibile.'**
  String get optEstimated;

  /// No description provided for @optKeepCurrent.
  ///
  /// In it, this message translates to:
  /// **'Tieni l’ordine attuale'**
  String get optKeepCurrent;

  /// No description provided for @optApply.
  ///
  /// In it, this message translates to:
  /// **'Applica'**
  String get optApply;

  /// No description provided for @optAlreadyBest.
  ///
  /// In it, this message translates to:
  /// **'L’ordine attuale è già il migliore trovato.'**
  String get optAlreadyBest;

  /// No description provided for @optTravelling.
  ///
  /// In it, this message translates to:
  /// **'In movimento'**
  String get optTravelling;

  /// No description provided for @optDayEnd.
  ///
  /// In it, this message translates to:
  /// **'Fine della giornata'**
  String get optDayEnd;

  /// No description provided for @optArrivalAt.
  ///
  /// In it, this message translates to:
  /// **'Arrivo a {name}'**
  String optArrivalAt(String name);

  /// No description provided for @optLate.
  ///
  /// In it, this message translates to:
  /// **'Ritardo sugli orari fissi'**
  String get optLate;

  /// No description provided for @optClosed.
  ///
  /// In it, this message translates to:
  /// **'Tappe fuori orario di apertura'**
  String get optClosed;

  /// No description provided for @optWasNumber.
  ///
  /// In it, this message translates to:
  /// **'prima era la {n}ª'**
  String optWasNumber(int n);

  /// No description provided for @optLateBy.
  ///
  /// In it, this message translates to:
  /// **'{duration} di ritardo'**
  String optLateBy(String duration);

  /// No description provided for @optOutsideHours.
  ///
  /// In it, this message translates to:
  /// **'fuori orario di apertura'**
  String get optOutsideHours;

  /// No description provided for @lodgingNights.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 notte} other{{count} notti}}, da {from} a {to}'**
  String lodgingNights(int count, String from, String to);

  /// No description provided for @lodgingsIntro.
  ///
  /// In it, this message translates to:
  /// **'L’alloggio diventa la partenza consigliata del mattino dopo e l’arrivo della sera, anche nell’ottimizzazione dell’ordine. In ogni giornata puoi scegliere un altro punto.'**
  String get lodgingsIntro;

  /// No description provided for @lodgingsNone.
  ///
  /// In it, this message translates to:
  /// **'Nessun pernottamento indicato.'**
  String get lodgingsNone;

  /// No description provided for @lodgingsUncovered.
  ///
  /// In it, this message translates to:
  /// **'Senza alloggio la notte di {dates}'**
  String lodgingsUncovered(String dates);

  /// No description provided for @lodgingsAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi pernottamento'**
  String get lodgingsAdd;

  /// No description provided for @lodgingWhere.
  ///
  /// In it, this message translates to:
  /// **'Dove dormi?'**
  String get lodgingWhere;

  /// No description provided for @lodgingWhereHint.
  ///
  /// In it, this message translates to:
  /// **'Hotel, appartamento, campeggio…'**
  String get lodgingWhereHint;

  /// No description provided for @lodgingPlaceRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli dove si trova l’alloggio.'**
  String get lodgingPlaceRequired;

  /// No description provided for @lodgingRemoved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” rimosso dai pernottamenti.'**
  String lodgingRemoved(String name);

  /// No description provided for @lodgingNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo pernottamento'**
  String get lodgingNew;

  /// No description provided for @lodgingEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica pernottamento'**
  String get lodgingEdit;

  /// No description provided for @lodgingPickPlace.
  ///
  /// In it, this message translates to:
  /// **'Scegli il luogo'**
  String get lodgingPickPlace;

  /// No description provided for @lodgingPickPlaceHint.
  ///
  /// In it, this message translates to:
  /// **'Dai tuoi luoghi o cercandolo su OpenStreetMap'**
  String get lodgingPickPlaceHint;

  /// No description provided for @lodgingTapToChange.
  ///
  /// In it, this message translates to:
  /// **'Tocca per cambiare'**
  String get lodgingTapToChange;

  /// No description provided for @lodgingFirstNight.
  ///
  /// In it, this message translates to:
  /// **'Prima notte'**
  String get lodgingFirstNight;

  /// No description provided for @lodgingNightsField.
  ///
  /// In it, this message translates to:
  /// **'Notti'**
  String get lodgingNightsField;

  /// No description provided for @lodgingCheckout.
  ///
  /// In it, this message translates to:
  /// **'Partenza {date}'**
  String lodgingCheckout(String date);

  /// No description provided for @lodgingNotes.
  ///
  /// In it, this message translates to:
  /// **'Note (prenotazione, orari del check-in…)'**
  String get lodgingNotes;

  /// No description provided for @planClearTime.
  ///
  /// In it, this message translates to:
  /// **'Togli orario'**
  String get planClearTime;

  /// No description provided for @dayTitleField.
  ///
  /// In it, this message translates to:
  /// **'Titolo'**
  String get dayTitleField;

  /// No description provided for @dayTitleHint.
  ///
  /// In it, this message translates to:
  /// **'Es. Roma antica'**
  String get dayTitleHint;

  /// No description provided for @dayStartTime.
  ///
  /// In it, this message translates to:
  /// **'Ora di partenza'**
  String get dayStartTime;

  /// No description provided for @dayStartTimeHelp.
  ///
  /// In it, this message translates to:
  /// **'Gli orari delle tappe partono da qui.'**
  String get dayStartTimeHelp;

  /// No description provided for @dayModeField.
  ///
  /// In it, this message translates to:
  /// **'Come ci si sposta'**
  String get dayModeField;

  /// No description provided for @dayModeHelp.
  ///
  /// In it, this message translates to:
  /// **'Vale per le tratte senza un mezzo scelto.'**
  String get dayModeHelp;

  /// No description provided for @dayStartFrom.
  ///
  /// In it, this message translates to:
  /// **'Si parte da'**
  String get dayStartFrom;

  /// No description provided for @dayEndAt.
  ///
  /// In it, this message translates to:
  /// **'La sera si arriva a'**
  String get dayEndAt;

  /// No description provided for @fieldNotes.
  ///
  /// In it, this message translates to:
  /// **'Note'**
  String get fieldNotes;

  /// No description provided for @anchorCustomHint.
  ///
  /// In it, this message translates to:
  /// **'Un punto qualsiasi, es. una tappa del viaggio on the road'**
  String get anchorCustomHint;

  /// No description provided for @anchorNoLodgings.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi i pernottamenti per avere partenza e arrivo consigliati.'**
  String get anchorNoLodgings;

  /// No description provided for @anchorAutoNone.
  ///
  /// In it, this message translates to:
  /// **'Consigliato (nessun alloggio)'**
  String get anchorAutoNone;

  /// No description provided for @anchorAuto.
  ///
  /// In it, this message translates to:
  /// **'Consigliato: {name}'**
  String anchorAuto(String name);

  /// No description provided for @anchorOther.
  ///
  /// In it, this message translates to:
  /// **'Un altro punto…'**
  String get anchorOther;

  /// No description provided for @anchorNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuno: dalla prima all’ultima tappa'**
  String get anchorNone;

  /// No description provided for @stopNameRequired.
  ///
  /// In it, this message translates to:
  /// **'Il nome è obbligatorio.'**
  String get stopNameRequired;

  /// No description provided for @stopEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica tappa'**
  String get stopEditTitle;

  /// No description provided for @stopDuration.
  ///
  /// In it, this message translates to:
  /// **'Durata della visita'**
  String get stopDuration;

  /// No description provided for @stopFixedTime.
  ///
  /// In it, this message translates to:
  /// **'Orario fisso (facoltativo)'**
  String get stopFixedTime;

  /// No description provided for @stopFixedTimeHelp.
  ///
  /// In it, this message translates to:
  /// **'Per visite prenotate o appuntamenti: la tappa non inizia prima di quest’ora.'**
  String get stopFixedTimeHelp;

  /// No description provided for @stopArrivalTime.
  ///
  /// In it, this message translates to:
  /// **'Orario di arrivo'**
  String get stopArrivalTime;

  /// No description provided for @stopOpeningHours.
  ///
  /// In it, this message translates to:
  /// **'Orari di apertura'**
  String get stopOpeningHours;

  /// No description provided for @stopOpeningHoursHelp.
  ///
  /// In it, this message translates to:
  /// **'Facoltativi, nel formato OpenStreetMap: es. Mo-Fr 09:00-13:00,15:00-19:00; Sa 10:00-13:00'**
  String get stopOpeningHoursHelp;

  /// No description provided for @stopNotesHint.
  ///
  /// In it, this message translates to:
  /// **'Biglietti, prenotazioni, cosa non perdere'**
  String get stopNotesHint;

  /// No description provided for @moveTo.
  ///
  /// In it, this message translates to:
  /// **'Sposta in'**
  String get moveTo;

  /// No description provided for @dayStopsLower.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{nessuna tappa} =1{1 tappa} other{{count} tappe}}'**
  String dayStopsLower(int count);

  /// No description provided for @docTooLarge.
  ///
  /// In it, this message translates to:
  /// **'“{name}” supera 20 MB: caricane una versione più leggera.'**
  String docTooLarge(String name);

  /// No description provided for @docUpload.
  ///
  /// In it, this message translates to:
  /// **'Carica documento'**
  String get docUpload;

  /// No description provided for @docEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessun documento'**
  String get docEmptyTitle;

  /// No description provided for @docEmptyBodyEdit.
  ///
  /// In it, this message translates to:
  /// **'Carica biglietti, prenotazioni e mappe (PDF, immagini, testo o carte d’imbarco, fino a 20 MB): tutti i partecipanti li avranno a portata di mano.'**
  String get docEmptyBodyEdit;

  /// No description provided for @docEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Biglietti e prenotazioni caricati dai partecipanti compariranno qui.'**
  String get docEmptyBody;

  /// No description provided for @docCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 documento} other{{count} documenti}}'**
  String docCount(int count);

  /// No description provided for @docLinkExpense.
  ///
  /// In it, this message translates to:
  /// **'Spesa: {name}'**
  String docLinkExpense(String name);

  /// No description provided for @docLinkLodging.
  ///
  /// In it, this message translates to:
  /// **'Pernottamento: {name}'**
  String docLinkLodging(String name);

  /// No description provided for @docLinkDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno {day}, {name}'**
  String docLinkDay(int day, String name);

  /// No description provided for @docOpenFailed.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile aprire “{name}”.'**
  String docOpenFailed(String name);

  /// No description provided for @docDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare il documento?'**
  String get docDeleteTitle;

  /// No description provided for @docDeleteBody.
  ///
  /// In it, this message translates to:
  /// **'“{name}” verrà eliminato anche per gli altri partecipanti.'**
  String docDeleteBody(String name);

  /// No description provided for @docDeleted.
  ///
  /// In it, this message translates to:
  /// **'“{name}” eliminato.'**
  String docDeleted(String name);

  /// No description provided for @docMeta.
  ///
  /// In it, this message translates to:
  /// **'{size}, caricato da {name} {date}'**
  String docMeta(String size, String name, String date);

  /// No description provided for @docActions.
  ///
  /// In it, this message translates to:
  /// **'Azioni sul documento'**
  String get docActions;

  /// No description provided for @docOpen.
  ///
  /// In it, this message translates to:
  /// **'Apri'**
  String get docOpen;

  /// No description provided for @docDownload.
  ///
  /// In it, this message translates to:
  /// **'Scarica'**
  String get docDownload;

  /// No description provided for @docLinkTo.
  ///
  /// In it, this message translates to:
  /// **'Collega a…'**
  String get docLinkTo;

  /// No description provided for @docUploaded.
  ///
  /// In it, this message translates to:
  /// **'“{name}” caricato.'**
  String docUploaded(String name);

  /// No description provided for @docWholeTrip.
  ///
  /// In it, this message translates to:
  /// **'Tutto il viaggio'**
  String get docWholeTrip;

  /// No description provided for @docLinkTitle.
  ///
  /// In it, this message translates to:
  /// **'Collega il documento'**
  String get docLinkTitle;

  /// No description provided for @docLinkedTo.
  ///
  /// In it, this message translates to:
  /// **'Collegato a'**
  String get docLinkedTo;

  /// No description provided for @docLinkedToHelp.
  ///
  /// In it, this message translates to:
  /// **'Lo ritrovi accanto alla giornata, alla tappa o alla spesa'**
  String get docLinkedToHelp;

  /// No description provided for @docUploading.
  ///
  /// In it, this message translates to:
  /// **'Caricamento…'**
  String get docUploading;

  /// No description provided for @docUploadShort.
  ///
  /// In it, this message translates to:
  /// **'Carica'**
  String get docUploadShort;

  /// No description provided for @expenseAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi spesa'**
  String get expenseAdd;

  /// No description provided for @expenseEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessuna spesa registrata'**
  String get expenseEmptyTitle;

  /// No description provided for @expenseEmptyBodyEdit.
  ///
  /// In it, this message translates to:
  /// **'Segna alloggi, biglietti e pasti man mano: vedrai quanto costa il viaggio e chi deve dare quanto a chi.'**
  String get expenseEmptyBodyEdit;

  /// No description provided for @expenseEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Quando i partecipanti segneranno le spese, qui troverai il totale e i conti da pareggiare.'**
  String get expenseEmptyBody;

  /// No description provided for @expenseFab.
  ///
  /// In it, this message translates to:
  /// **'Spesa'**
  String get expenseFab;

  /// No description provided for @budgetTotal.
  ///
  /// In it, this message translates to:
  /// **'Spesa totale'**
  String get budgetTotal;

  /// No description provided for @budgetCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 spesa} other{{count} spese}}'**
  String budgetCount(int count);

  /// No description provided for @budgetPerPerson.
  ///
  /// In it, this message translates to:
  /// **'{amount} a testa'**
  String budgetPerPerson(String amount);

  /// No description provided for @budgetByCategory.
  ///
  /// In it, this message translates to:
  /// **'Per categoria'**
  String get budgetByCategory;

  /// No description provided for @budgetBalances.
  ///
  /// In it, this message translates to:
  /// **'Conti tra i partecipanti'**
  String get budgetBalances;

  /// No description provided for @budgetFormerMember.
  ///
  /// In it, this message translates to:
  /// **'{name} (non partecipa più)'**
  String budgetFormerMember(String name);

  /// No description provided for @budgetPaidShare.
  ///
  /// In it, this message translates to:
  /// **'Ha pagato {paid}, quota {share}'**
  String budgetPaidShare(String paid, String share);

  /// No description provided for @budgetGave.
  ///
  /// In it, this message translates to:
  /// **'ha dato {amount}'**
  String budgetGave(String amount);

  /// No description provided for @budgetReceived.
  ///
  /// In it, this message translates to:
  /// **'ha ricevuto {amount}'**
  String budgetReceived(String amount);

  /// No description provided for @budgetEven.
  ///
  /// In it, this message translates to:
  /// **'in pari'**
  String get budgetEven;

  /// No description provided for @budgetSettled.
  ///
  /// In it, this message translates to:
  /// **'I conti sono in pari'**
  String get budgetSettled;

  /// No description provided for @budgetToSettle.
  ///
  /// In it, this message translates to:
  /// **'Per pareggiare'**
  String get budgetToSettle;

  /// No description provided for @budgetNobodyOwes.
  ///
  /// In it, this message translates to:
  /// **'Nessuno deve niente agli altri.'**
  String get budgetNobodyOwes;

  /// No description provided for @budgetGivesTo.
  ///
  /// In it, this message translates to:
  /// **' dà a '**
  String get budgetGivesTo;

  /// No description provided for @expenseSettlement.
  ///
  /// In it, this message translates to:
  /// **'Rimborso'**
  String get expenseSettlement;

  /// No description provided for @budgetClosed.
  ///
  /// In it, this message translates to:
  /// **'Conti chiusi'**
  String get budgetClosed;

  /// No description provided for @budgetClosedHint.
  ///
  /// In it, this message translates to:
  /// **'Tutti i rimborsi sono stati segnati come pagati.'**
  String get budgetClosedHint;

  /// No description provided for @budgetReimbursements.
  ///
  /// In it, this message translates to:
  /// **'Rimborsi segnati'**
  String get budgetReimbursements;

  /// No description provided for @settleOne.
  ///
  /// In it, this message translates to:
  /// **'Segna come pagato'**
  String get settleOne;

  /// No description provided for @settleAll.
  ///
  /// In it, this message translates to:
  /// **'Segna tutti'**
  String get settleAll;

  /// No description provided for @settleOneTitle.
  ///
  /// In it, this message translates to:
  /// **'Segnare come pagato?'**
  String get settleOneTitle;

  /// No description provided for @settleAllTitle.
  ///
  /// In it, this message translates to:
  /// **'Segnare tutti come pagati?'**
  String get settleAllTitle;

  /// No description provided for @settleLine.
  ///
  /// In it, this message translates to:
  /// **'{from} ha dato {amount} a {to}'**
  String settleLine(String from, String amount, String to);

  /// No description provided for @settleHint.
  ///
  /// In it, this message translates to:
  /// **'Il rimborso entra nei saldi (non nel totale speso) e si può annullare.'**
  String get settleHint;

  /// No description provided for @settleConfirm.
  ///
  /// In it, this message translates to:
  /// **'Segna come pagato'**
  String get settleConfirm;

  /// No description provided for @settleDone.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Rimborso segnato} other{{count} rimborsi segnati}}'**
  String settleDone(int count);

  /// No description provided for @settlementDescription.
  ///
  /// In it, this message translates to:
  /// **'Rimborso da {from} a {to}'**
  String settlementDescription(String from, String to);

  /// No description provided for @settleUndo.
  ///
  /// In it, this message translates to:
  /// **'Annulla il rimborso'**
  String get settleUndo;

  /// No description provided for @settleUndoTitle.
  ///
  /// In it, this message translates to:
  /// **'Annullare il rimborso?'**
  String get settleUndoTitle;

  /// No description provided for @notifSettlementAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha segnato come pagato: {subject} ({amount})'**
  String notifSettlementAdded(String actor, String subject, String amount);

  /// No description provided for @docWholeTripGroup.
  ///
  /// In it, this message translates to:
  /// **'Tutto il viaggio'**
  String get docWholeTripGroup;

  /// No description provided for @listAnd.
  ///
  /// In it, this message translates to:
  /// **'{rest} e {last}'**
  String listAnd(String rest, String last);

  /// No description provided for @expenseSplitAll.
  ///
  /// In it, this message translates to:
  /// **'divisa tra tutti'**
  String get expenseSplitAll;

  /// No description provided for @expenseSplitOnly.
  ///
  /// In it, this message translates to:
  /// **'solo per {name}'**
  String expenseSplitOnly(String name);

  /// No description provided for @expenseSplitBetween.
  ///
  /// In it, this message translates to:
  /// **'divisa tra {names}'**
  String expenseSplitBetween(String names);

  /// No description provided for @expensePaidBy.
  ///
  /// In it, this message translates to:
  /// **'Pagata da {name}'**
  String expensePaidBy(String name);

  /// No description provided for @formerSuffix.
  ///
  /// In it, this message translates to:
  /// **' (ex)'**
  String get formerSuffix;

  /// No description provided for @expenseErrDescription.
  ///
  /// In it, this message translates to:
  /// **'Scrivi a cosa si riferisce.'**
  String get expenseErrDescription;

  /// No description provided for @expenseErrAmount.
  ///
  /// In it, this message translates to:
  /// **'Importo non valido, es. 12,50.'**
  String get expenseErrAmount;

  /// No description provided for @expenseErrRate.
  ///
  /// In it, this message translates to:
  /// **'Indica il cambio.'**
  String get expenseErrRate;

  /// No description provided for @expenseErrPaidBy.
  ///
  /// In it, this message translates to:
  /// **'Chi ha pagato?'**
  String get expenseErrPaidBy;

  /// No description provided for @expenseErrSplit.
  ///
  /// In it, this message translates to:
  /// **'Scegli almeno una persona.'**
  String get expenseErrSplit;

  /// No description provided for @expenseDeleted.
  ///
  /// In it, this message translates to:
  /// **'“{name}” eliminata dalle spese.'**
  String expenseDeleted(String name);

  /// No description provided for @expenseNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova spesa'**
  String get expenseNew;

  /// No description provided for @expenseEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica spesa'**
  String get expenseEdit;

  /// No description provided for @expenseDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina spesa'**
  String get expenseDelete;

  /// No description provided for @expenseDescription.
  ///
  /// In it, this message translates to:
  /// **'Descrizione'**
  String get expenseDescription;

  /// No description provided for @expenseDescriptionHint.
  ///
  /// In it, this message translates to:
  /// **'Es. Cena a Trastevere'**
  String get expenseDescriptionHint;

  /// No description provided for @expenseAmount.
  ///
  /// In it, this message translates to:
  /// **'Importo'**
  String get expenseAmount;

  /// No description provided for @expenseCurrency.
  ///
  /// In it, this message translates to:
  /// **'Valuta'**
  String get expenseCurrency;

  /// No description provided for @expenseRate.
  ///
  /// In it, this message translates to:
  /// **'Cambio: 1 {from} in {to}'**
  String expenseRate(String from, String to);

  /// No description provided for @expenseRateHelp.
  ///
  /// In it, this message translates to:
  /// **'Il valore del cambio il giorno della spesa'**
  String get expenseRateHelp;

  /// No description provided for @expenseRateEcb.
  ///
  /// In it, this message translates to:
  /// **'Cambio BCE del {date}'**
  String expenseRateEcb(String date);

  /// No description provided for @expenseRateEcbOffline.
  ///
  /// In it, this message translates to:
  /// **'Ultimo cambio BCE noto, del {date} (senza rete)'**
  String expenseRateEcbOffline(String date);

  /// No description provided for @expenseRateEcbEquals.
  ///
  /// In it, this message translates to:
  /// **'{source}: pari a {amount}'**
  String expenseRateEcbEquals(String source, String amount);

  /// No description provided for @expenseRateEquals.
  ///
  /// In it, this message translates to:
  /// **'Pari a {amount}'**
  String expenseRateEquals(String amount);

  /// No description provided for @expenseCategory.
  ///
  /// In it, this message translates to:
  /// **'Categoria'**
  String get expenseCategory;

  /// No description provided for @expensePaidByField.
  ///
  /// In it, this message translates to:
  /// **'Pagata da'**
  String get expensePaidByField;

  /// No description provided for @expenseSplitField.
  ///
  /// In it, this message translates to:
  /// **'Divisa tra'**
  String get expenseSplitField;

  /// No description provided for @expenseEveryone.
  ///
  /// In it, this message translates to:
  /// **'Tutti'**
  String get expenseEveryone;

  /// No description provided for @expenseOnePerson.
  ///
  /// In it, this message translates to:
  /// **'Tutto a carico di una persona'**
  String get expenseOnePerson;

  /// No description provided for @expenseAboutEach.
  ///
  /// In it, this message translates to:
  /// **'Circa {amount} a testa'**
  String expenseAboutEach(String amount);

  /// No description provided for @expenseDayOptional.
  ///
  /// In it, this message translates to:
  /// **'Giornata (facoltativa)'**
  String get expenseDayOptional;

  /// No description provided for @expenseStopOptional.
  ///
  /// In it, this message translates to:
  /// **'Tappa (facoltativa)'**
  String get expenseStopOptional;

  /// No description provided for @expenseNoStop.
  ///
  /// In it, this message translates to:
  /// **'Nessuna tappa in particolare'**
  String get expenseNoStop;

  /// No description provided for @openingClosed.
  ///
  /// In it, this message translates to:
  /// **'Chiuso in questo giorno'**
  String get openingClosed;

  /// No description provided for @tripAllTrips.
  ///
  /// In it, this message translates to:
  /// **'Tutti i viaggi'**
  String get tripAllTrips;

  /// No description provided for @coverageOutside.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Un luogo del viaggio è fuori dalle zone coperte} other{{count} luoghi del viaggio sono fuori dalle zone coperte}} ({regions})'**
  String coverageOutside(int count, String regions);

  /// No description provided for @coverageRouting.
  ///
  /// In it, this message translates to:
  /// **'lì i tempi di percorso sono stimati.'**
  String get coverageRouting;

  /// No description provided for @coverageMap.
  ///
  /// In it, this message translates to:
  /// **'lì la mappa è meno dettagliata e non si scarica per l’uso offline.'**
  String get coverageMap;

  /// No description provided for @coverageBoth.
  ///
  /// In it, this message translates to:
  /// **'lì i tempi di percorso sono stimati e la mappa è meno dettagliata.'**
  String get coverageBoth;

  /// No description provided for @coveragePlaces.
  ///
  /// In it, this message translates to:
  /// **'Fuori zona: {places}'**
  String coveragePlaces(String places);

  /// No description provided for @coverageMore.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{un altro} other{altri {count}}}'**
  String coverageMore(int count);

  /// No description provided for @coverageHide.
  ///
  /// In it, this message translates to:
  /// **'Nascondi'**
  String get coverageHide;

  /// No description provided for @receiptTake.
  ///
  /// In it, this message translates to:
  /// **'Da scontrino'**
  String get receiptTake;

  /// No description provided for @receiptTakeFab.
  ///
  /// In it, this message translates to:
  /// **'Scontrino'**
  String get receiptTakeFab;

  /// No description provided for @receiptTakeFailed.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile scattare la foto: inserisci la spesa a mano.'**
  String get receiptTakeFailed;

  /// No description provided for @receiptPhoto.
  ///
  /// In it, this message translates to:
  /// **'Foto dello scontrino'**
  String get receiptPhoto;

  /// No description provided for @receiptAttach.
  ///
  /// In it, this message translates to:
  /// **'Allega la foto alla spesa'**
  String get receiptAttach;

  /// No description provided for @receiptUploadLabel.
  ///
  /// In it, this message translates to:
  /// **'Foto dello scontrino “{name}”'**
  String receiptUploadLabel(String name);

  /// No description provided for @splitModeEqual.
  ///
  /// In it, this message translates to:
  /// **'Parti uguali'**
  String get splitModeEqual;

  /// No description provided for @splitModeShares.
  ///
  /// In it, this message translates to:
  /// **'Quote'**
  String get splitModeShares;

  /// No description provided for @splitModeAmounts.
  ///
  /// In it, this message translates to:
  /// **'Importi'**
  String get splitModeAmounts;

  /// No description provided for @expenseSplitByShares.
  ///
  /// In it, this message translates to:
  /// **'{split}, per quote'**
  String expenseSplitByShares(String split);

  /// No description provided for @expenseSplitByAmounts.
  ///
  /// In it, this message translates to:
  /// **'{split}, per importi'**
  String expenseSplitByAmounts(String split);

  /// No description provided for @expenseSharesSuffix.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{quota} other{quote}}'**
  String expenseSharesSuffix(num count);

  /// No description provided for @expenseErrShares.
  ///
  /// In it, this message translates to:
  /// **'Indica per ogni persona una quota maggiore di zero (es. 1, 2 o 0,5).'**
  String get expenseErrShares;

  /// No description provided for @expenseErrAmounts.
  ///
  /// In it, this message translates to:
  /// **'Gli importi delle persone devono fare il totale della spesa.'**
  String get expenseErrAmounts;

  /// No description provided for @expenseAmountsOk.
  ///
  /// In it, this message translates to:
  /// **'Gli importi fanno il totale.'**
  String get expenseAmountsOk;

  /// No description provided for @expenseAmountsLeft.
  ///
  /// In it, this message translates to:
  /// **'Mancano {amount} per arrivare al totale.'**
  String expenseAmountsLeft(String amount);

  /// No description provided for @expenseAmountsOver.
  ///
  /// In it, this message translates to:
  /// **'Gli importi superano il totale di {amount}.'**
  String expenseAmountsOver(String amount);

  /// No description provided for @photosQueued.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 foto in coda: partirà appena torna la rete.} other{{count} foto in coda: partiranno appena torna la rete.}}'**
  String photosQueued(int count);

  /// No description provided for @photosPending.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 foto in attesa di invio} other{{count} foto in attesa di invio}}'**
  String photosPending(int count);

  /// No description provided for @photosSendNow.
  ///
  /// In it, this message translates to:
  /// **'Invia ora'**
  String get photosSendNow;

  /// No description provided for @photoUploadLabel.
  ///
  /// In it, this message translates to:
  /// **'Foto “{name}”'**
  String photoUploadLabel(String name);

  /// No description provided for @photosGrid.
  ///
  /// In it, this message translates to:
  /// **'Elenco'**
  String get photosGrid;

  /// No description provided for @photosMap.
  ///
  /// In it, this message translates to:
  /// **'Mappa'**
  String get photosMap;

  /// No description provided for @photosWithoutPosition.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 foto senza posizione non è sulla mappa.} other{{count} foto senza posizione non sono sulla mappa.}}'**
  String photosWithoutPosition(int count);

  /// No description provided for @tripSectionLists.
  ///
  /// In it, this message translates to:
  /// **'Liste'**
  String get tripSectionLists;

  /// No description provided for @checklistTodo.
  ///
  /// In it, this message translates to:
  /// **'Da fare'**
  String get checklistTodo;

  /// No description provided for @checklistPacking.
  ///
  /// In it, this message translates to:
  /// **'Bagagli'**
  String get checklistPacking;

  /// No description provided for @checklistProgress.
  ///
  /// In it, this message translates to:
  /// **'{done} di {total}'**
  String checklistProgress(int done, int total);

  /// No description provided for @checklistAddTodo.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi una cosa da fare'**
  String get checklistAddTodo;

  /// No description provided for @checklistAddPacking.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi qualcosa da portare'**
  String get checklistAddPacking;

  /// No description provided for @checklistMoreDetails.
  ///
  /// In it, this message translates to:
  /// **'Altri dettagli'**
  String get checklistMoreDetails;

  /// No description provided for @checklistEmptyTodo.
  ///
  /// In it, this message translates to:
  /// **'Prenotazioni, biglietti, assicurazione: scrivi qui cosa c’è da fare e dividetevi i compiti.'**
  String get checklistEmptyTodo;

  /// No description provided for @checklistEmptyPacking.
  ///
  /// In it, this message translates to:
  /// **'Ancora niente in valigia. Una voce “per ognuno”, come il documento d’identità, la spunta ciascuno per sé.'**
  String get checklistEmptyPacking;

  /// No description provided for @checklistEmptyReadOnly.
  ///
  /// In it, this message translates to:
  /// **'La lista è ancora vuota.'**
  String get checklistEmptyReadOnly;

  /// No description provided for @checklistPerPerson.
  ///
  /// In it, this message translates to:
  /// **'Per ognuno'**
  String get checklistPerPerson;

  /// No description provided for @checklistPerPersonHint.
  ///
  /// In it, this message translates to:
  /// **'Ognuno la spunta per sé, come il documento d’identità.'**
  String get checklistPerPersonHint;

  /// No description provided for @checklistPerPersonCount.
  ///
  /// In it, this message translates to:
  /// **'Per ognuno: {done} di {total}'**
  String checklistPerPersonCount(int done, int total);

  /// No description provided for @checklistAssignee.
  ///
  /// In it, this message translates to:
  /// **'Se ne occupa {name}'**
  String checklistAssignee(String name);

  /// No description provided for @checklistDue.
  ///
  /// In it, this message translates to:
  /// **'Entro {date}'**
  String checklistDue(String date);

  /// No description provided for @checklistDoneBy.
  ///
  /// In it, this message translates to:
  /// **'Fatto da {name}'**
  String checklistDoneBy(String name);

  /// No description provided for @checklistNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce'**
  String get checklistNew;

  /// No description provided for @checklistEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica voce'**
  String get checklistEdit;

  /// No description provided for @checklistText.
  ///
  /// In it, this message translates to:
  /// **'Voce'**
  String get checklistText;

  /// No description provided for @checklistAssigneeLabel.
  ///
  /// In it, this message translates to:
  /// **'Chi se ne occupa'**
  String get checklistAssigneeLabel;

  /// No description provided for @checklistNobody.
  ///
  /// In it, this message translates to:
  /// **'Nessuno in particolare'**
  String get checklistNobody;

  /// No description provided for @checklistDueLabel.
  ///
  /// In it, this message translates to:
  /// **'Scadenza'**
  String get checklistDueLabel;

  /// No description provided for @checklistNoDue.
  ///
  /// In it, this message translates to:
  /// **'Nessuna scadenza'**
  String get checklistNoDue;

  /// No description provided for @checklistDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina voce'**
  String get checklistDelete;

  /// No description provided for @checklistDeleted.
  ///
  /// In it, this message translates to:
  /// **'“{name}” eliminata dalle liste'**
  String checklistDeleted(String name);

  /// No description provided for @checklistErrText.
  ///
  /// In it, this message translates to:
  /// **'Scrivi la voce.'**
  String get checklistErrText;

  /// No description provided for @offlineNewChecklistItem.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce “{name}”'**
  String offlineNewChecklistItem(String name);

  /// No description provided for @offlineEditChecklistItem.
  ///
  /// In it, this message translates to:
  /// **'Modifica della voce “{name}”'**
  String offlineEditChecklistItem(String name);

  /// No description provided for @offlineDeleteChecklistItem.
  ///
  /// In it, this message translates to:
  /// **'Eliminazione della voce “{name}”'**
  String offlineDeleteChecklistItem(String name);

  /// No description provided for @offlineCheckItem.
  ///
  /// In it, this message translates to:
  /// **'Spunta di “{name}”'**
  String offlineCheckItem(String name);

  /// No description provided for @offlineUncheckItem.
  ///
  /// In it, this message translates to:
  /// **'Spunta tolta da “{name}”'**
  String offlineUncheckItem(String name);

  /// No description provided for @offlineReorderChecklist.
  ///
  /// In it, this message translates to:
  /// **'Nuovo ordine della lista'**
  String get offlineReorderChecklist;

  /// No description provided for @notifChecklistAssigned.
  ///
  /// In it, this message translates to:
  /// **'{actor} ti ha affidato “{subject}”'**
  String notifChecklistAssigned(String actor, String subject);

  /// No description provided for @budgetPlanTitle.
  ///
  /// In it, this message translates to:
  /// **'Budget previsto'**
  String get budgetPlanTitle;

  /// No description provided for @budgetPlanSet.
  ///
  /// In it, this message translates to:
  /// **'Fissa un budget'**
  String get budgetPlanSet;

  /// No description provided for @budgetPlanEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica il budget'**
  String get budgetPlanEdit;

  /// No description provided for @budgetPlanHelp.
  ///
  /// In it, this message translates to:
  /// **'Quanto pensate di spendere, deciso insieme prima di partire. Si confronta con le spese man mano che arrivano.'**
  String get budgetPlanHelp;

  /// No description provided for @budgetPlanForGroup.
  ///
  /// In it, this message translates to:
  /// **'Per il gruppo'**
  String get budgetPlanForGroup;

  /// No description provided for @budgetPlanForPerson.
  ///
  /// In it, this message translates to:
  /// **'A persona'**
  String get budgetPlanForPerson;

  /// No description provided for @budgetPlanTotal.
  ///
  /// In it, this message translates to:
  /// **'Totale'**
  String get budgetPlanTotal;

  /// No description provided for @budgetPlanByCategory.
  ///
  /// In it, this message translates to:
  /// **'Per categoria'**
  String get budgetPlanByCategory;

  /// No description provided for @budgetPlanByCategoryHelp.
  ///
  /// In it, this message translates to:
  /// **'Facoltativo. Senza totale, il budget è la somma delle categorie.'**
  String get budgetPlanByCategoryHelp;

  /// No description provided for @budgetPlanRemove.
  ///
  /// In it, this message translates to:
  /// **'Togli il budget'**
  String get budgetPlanRemove;

  /// No description provided for @budgetPlanErrAmount.
  ///
  /// In it, this message translates to:
  /// **'Gli importi devono essere maggiori di zero, con al massimo due decimali.'**
  String get budgetPlanErrAmount;

  /// No description provided for @budgetPlanErrEmpty.
  ///
  /// In it, this message translates to:
  /// **'Indica il totale o almeno una categoria.'**
  String get budgetPlanErrEmpty;

  /// No description provided for @budgetPlanGroupNote.
  ///
  /// In it, this message translates to:
  /// **'Per il gruppo'**
  String get budgetPlanGroupNote;

  /// No description provided for @budgetPlanPerPersonNote.
  ///
  /// In it, this message translates to:
  /// **'{amount} a persona, {count, plural, =1{1 persona} other{{count} persone}}'**
  String budgetPlanPerPersonNote(String amount, int count);

  /// No description provided for @budgetPlanGroupEquivalent.
  ///
  /// In it, this message translates to:
  /// **'{amount} per il gruppo ({count} persone)'**
  String budgetPlanGroupEquivalent(String amount, int count);

  /// No description provided for @budgetPlanPersonEquivalent.
  ///
  /// In it, this message translates to:
  /// **'{amount} a persona'**
  String budgetPlanPersonEquivalent(String amount);

  /// No description provided for @budgetPlanSpentOf.
  ///
  /// In it, this message translates to:
  /// **'Speso {spent} di {planned}'**
  String budgetPlanSpentOf(String spent, String planned);

  /// No description provided for @budgetPlanLeft.
  ///
  /// In it, this message translates to:
  /// **'Restano {amount}'**
  String budgetPlanLeft(String amount);

  /// No description provided for @budgetPlanOver.
  ///
  /// In it, this message translates to:
  /// **'Sforato di {amount}'**
  String budgetPlanOver(String amount);

  /// No description provided for @budgetPlanForecast.
  ///
  /// In it, this message translates to:
  /// **'A questo ritmo, {amount} a fine viaggio'**
  String budgetPlanForecast(String amount);

  /// No description provided for @offlineEditBudget.
  ///
  /// In it, this message translates to:
  /// **'Modifica del budget'**
  String get offlineEditBudget;

  /// No description provided for @notifBudgetAlmostReached.
  ///
  /// In it, this message translates to:
  /// **'Le spese hanno superato il 90% del budget ({amount})'**
  String notifBudgetAlmostReached(String amount);

  /// No description provided for @notifBudgetExceeded.
  ///
  /// In it, this message translates to:
  /// **'Le spese hanno superato il budget ({amount})'**
  String notifBudgetExceeded(String amount);

  /// No description provided for @tripSectionProposals.
  ///
  /// In it, this message translates to:
  /// **'Proposte'**
  String get tripSectionProposals;

  /// No description provided for @proposalsIntro.
  ///
  /// In it, this message translates to:
  /// **'Chiedete al gruppo e decidete insieme: ognuno vota e la scelta può diventare una tappa.'**
  String get proposalsIntro;

  /// No description provided for @proposalsNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova proposta'**
  String get proposalsNew;

  /// No description provided for @proposalsEmptyTitle.
  ///
  /// In it, this message translates to:
  /// **'Nessuna proposta'**
  String get proposalsEmptyTitle;

  /// No description provided for @proposalsEmptyBody.
  ///
  /// In it, this message translates to:
  /// **'Proponi dove cenare, cosa visitare o come muovervi: gli altri votano e la scelta può diventare una tappa.'**
  String get proposalsEmptyBody;

  /// No description provided for @proposalsOpen.
  ///
  /// In it, this message translates to:
  /// **'Da votare'**
  String get proposalsOpen;

  /// No description provided for @proposalsClosed.
  ///
  /// In it, this message translates to:
  /// **'Decise'**
  String get proposalsClosed;

  /// No description provided for @proposalBy.
  ///
  /// In it, this message translates to:
  /// **'Proposta da {name}'**
  String proposalBy(String name);

  /// No description provided for @proposalDeadline.
  ///
  /// In it, this message translates to:
  /// **'Si vota fino al {date}'**
  String proposalDeadline(String date);

  /// No description provided for @proposalExpired.
  ///
  /// In it, this message translates to:
  /// **'Scaduta: da chiudere'**
  String get proposalExpired;

  /// No description provided for @proposalMultiple.
  ///
  /// In it, this message translates to:
  /// **'Più scelte'**
  String get proposalMultiple;

  /// No description provided for @proposalVotes.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{nessun voto} =1{1 voto} other{{count} voti}}'**
  String proposalVotes(int count);

  /// No description provided for @proposalVoters.
  ///
  /// In it, this message translates to:
  /// **'Hanno votato in {voters} su {members}'**
  String proposalVoters(int voters, int members);

  /// No description provided for @proposalAddOption.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi un’opzione'**
  String get proposalAddOption;

  /// No description provided for @proposalClose.
  ///
  /// In it, this message translates to:
  /// **'Chiudi'**
  String get proposalClose;

  /// No description provided for @proposalCloseTitle.
  ///
  /// In it, this message translates to:
  /// **'Chiudi la proposta'**
  String get proposalCloseTitle;

  /// No description provided for @proposalCloseHint.
  ///
  /// In it, this message translates to:
  /// **'Scegli l’opzione decisa: gli altri ricevono una notifica.'**
  String get proposalCloseHint;

  /// No description provided for @proposalTie.
  ///
  /// In it, this message translates to:
  /// **'Parità: scegli tu tra le più votate.'**
  String get proposalTie;

  /// No description provided for @proposalReopen.
  ///
  /// In it, this message translates to:
  /// **'Riapri'**
  String get proposalReopen;

  /// No description provided for @proposalEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica'**
  String get proposalEdit;

  /// No description provided for @proposalDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina'**
  String get proposalDelete;

  /// No description provided for @proposalMoreActions.
  ///
  /// In it, this message translates to:
  /// **'Altre azioni'**
  String get proposalMoreActions;

  /// No description provided for @proposalDeleted.
  ///
  /// In it, this message translates to:
  /// **'Proposta eliminata: “{question}”'**
  String proposalDeleted(String question);

  /// No description provided for @proposalDecidedBy.
  ///
  /// In it, this message translates to:
  /// **'Decisa da {name}'**
  String proposalDecidedBy(String name);

  /// No description provided for @proposalDecided.
  ///
  /// In it, this message translates to:
  /// **'Decisa'**
  String get proposalDecided;

  /// No description provided for @proposalAddStop.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi come tappa'**
  String get proposalAddStop;

  /// No description provided for @proposalStopInPlan.
  ///
  /// In it, this message translates to:
  /// **'Nel programma'**
  String get proposalStopInPlan;

  /// No description provided for @proposalStopAdded.
  ///
  /// In it, this message translates to:
  /// **'“{name}” aggiunta al {day}'**
  String proposalStopAdded(String name, String day);

  /// No description provided for @proposalPickDay.
  ///
  /// In it, this message translates to:
  /// **'In quale giornata?'**
  String get proposalPickDay;

  /// No description provided for @proposalRemoveOption.
  ///
  /// In it, this message translates to:
  /// **'Togli l’opzione'**
  String get proposalRemoveOption;

  /// No description provided for @proposalEditTitle.
  ///
  /// In it, this message translates to:
  /// **'Modifica la proposta'**
  String get proposalEditTitle;

  /// No description provided for @proposalQuestion.
  ///
  /// In it, this message translates to:
  /// **'Domanda'**
  String get proposalQuestion;

  /// No description provided for @proposalQuestionHint.
  ///
  /// In it, this message translates to:
  /// **'Es. Dove ceniamo sabato?'**
  String get proposalQuestionHint;

  /// No description provided for @proposalDay.
  ///
  /// In it, this message translates to:
  /// **'Giornata'**
  String get proposalDay;

  /// No description provided for @proposalNoDay.
  ///
  /// In it, this message translates to:
  /// **'Nessuna in particolare'**
  String get proposalNoDay;

  /// No description provided for @proposalDeadlineLabel.
  ///
  /// In it, this message translates to:
  /// **'Si vota fino al'**
  String get proposalDeadlineLabel;

  /// No description provided for @proposalNoDeadline.
  ///
  /// In it, this message translates to:
  /// **'Nessuna scadenza'**
  String get proposalNoDeadline;

  /// No description provided for @proposalMultipleLabel.
  ///
  /// In it, this message translates to:
  /// **'Si possono votare più opzioni'**
  String get proposalMultipleLabel;

  /// No description provided for @proposalOptions.
  ///
  /// In it, this message translates to:
  /// **'Opzioni'**
  String get proposalOptions;

  /// No description provided for @proposalOptionHint.
  ///
  /// In it, this message translates to:
  /// **'Opzione {n}'**
  String proposalOptionHint(int n);

  /// No description provided for @proposalPickPlace.
  ///
  /// In it, this message translates to:
  /// **'Scegli un luogo'**
  String get proposalPickPlace;

  /// No description provided for @proposalErrQuestion.
  ///
  /// In it, this message translates to:
  /// **'Scrivi la domanda.'**
  String get proposalErrQuestion;

  /// No description provided for @proposalErrOptions.
  ///
  /// In it, this message translates to:
  /// **'Servono almeno due opzioni.'**
  String get proposalErrOptions;

  /// No description provided for @proposalOptionText.
  ///
  /// In it, this message translates to:
  /// **'Opzione'**
  String get proposalOptionText;

  /// No description provided for @proposalOptionNote.
  ///
  /// In it, this message translates to:
  /// **'Nota (facoltativa)'**
  String get proposalOptionNote;

  /// No description provided for @proposalsBanner.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 proposta da votare per questa giornata} other{{count} proposte da votare per questa giornata}}'**
  String proposalsBanner(int count);

  /// No description provided for @proposalsBannerAction.
  ///
  /// In it, this message translates to:
  /// **'Vota'**
  String get proposalsBannerAction;

  /// No description provided for @notifProposalAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} propone: “{subject}”'**
  String notifProposalAdded(String actor, String subject);

  /// No description provided for @notifProposalClosed.
  ///
  /// In it, this message translates to:
  /// **'{actor} ha chiuso “{subject}”: {detail}'**
  String notifProposalClosed(String actor, String subject, String detail);

  /// No description provided for @offlineNewProposal.
  ///
  /// In it, this message translates to:
  /// **'Nuova proposta “{question}”'**
  String offlineNewProposal(String question);

  /// No description provided for @offlineEditProposal.
  ///
  /// In it, this message translates to:
  /// **'Modifica della proposta “{question}”'**
  String offlineEditProposal(String question);

  /// No description provided for @offlineDeleteProposal.
  ///
  /// In it, this message translates to:
  /// **'Eliminazione della proposta “{question}”'**
  String offlineDeleteProposal(String question);

  /// No description provided for @offlineAddOption.
  ///
  /// In it, this message translates to:
  /// **'Nuova opzione “{name}”'**
  String offlineAddOption(String name);

  /// No description provided for @offlineDeleteOption.
  ///
  /// In it, this message translates to:
  /// **'Eliminazione dell’opzione “{name}”'**
  String offlineDeleteOption(String name);

  /// No description provided for @offlineVote.
  ///
  /// In it, this message translates to:
  /// **'Voto su “{question}”'**
  String offlineVote(String question);

  /// No description provided for @offlineCloseProposal.
  ///
  /// In it, this message translates to:
  /// **'Chiusura della proposta “{question}”'**
  String offlineCloseProposal(String question);

  /// No description provided for @offlineReopenProposal.
  ///
  /// In it, this message translates to:
  /// **'Riapertura della proposta “{question}”'**
  String offlineReopenProposal(String question);

  /// No description provided for @linkCopy.
  ///
  /// In it, this message translates to:
  /// **'Copia il link'**
  String get linkCopy;

  /// No description provided for @linkShare.
  ///
  /// In it, this message translates to:
  /// **'Condividi'**
  String get linkShare;

  /// No description provided for @linkCopied.
  ///
  /// In it, this message translates to:
  /// **'Link copiato.'**
  String get linkCopied;

  /// No description provided for @linkRegenerate.
  ///
  /// In it, this message translates to:
  /// **'Nuovo link'**
  String get linkRegenerate;

  /// No description provided for @linkRegenerateHint.
  ///
  /// In it, this message translates to:
  /// **'Il link di prima smetterà di funzionare.'**
  String get linkRegenerateHint;

  /// No description provided for @linkRevoke.
  ///
  /// In it, this message translates to:
  /// **'Ritira il link'**
  String get linkRevoke;

  /// No description provided for @linkRevoked.
  ///
  /// In it, this message translates to:
  /// **'Link ritirato.'**
  String get linkRevoked;

  /// No description provided for @reminderDayTitle.
  ///
  /// In it, this message translates to:
  /// **'Tra {minutes} min si parte'**
  String reminderDayTitle(int minutes);

  /// No description provided for @reminderDayBody.
  ///
  /// In it, this message translates to:
  /// **'{day}: partenza alle {time}'**
  String reminderDayBody(String day, String time);

  /// No description provided for @reminderDayBodyFrom.
  ///
  /// In it, this message translates to:
  /// **'{day}: partenza alle {time} da {place}'**
  String reminderDayBodyFrom(String day, String time, String place);

  /// No description provided for @reminderStopTitle.
  ///
  /// In it, this message translates to:
  /// **'Tra {minutes} min si parte per {stop}'**
  String reminderStopTitle(int minutes, String stop);

  /// No description provided for @reminderStopBody.
  ///
  /// In it, this message translates to:
  /// **'Arrivo alle {time}, {duration} {mode}'**
  String reminderStopBody(String time, String duration, String mode);

  /// No description provided for @channelGroupName.
  ///
  /// In it, this message translates to:
  /// **'Notifiche del gruppo'**
  String get channelGroupName;

  /// No description provided for @channelGroupDescription.
  ///
  /// In it, this message translates to:
  /// **'Modifiche, spese e proposte dei compagni di viaggio'**
  String get channelGroupDescription;

  /// No description provided for @channelRemindersName.
  ///
  /// In it, this message translates to:
  /// **'Promemoria di tappe e spostamenti'**
  String get channelRemindersName;

  /// No description provided for @channelRemindersDescription.
  ///
  /// In it, this message translates to:
  /// **'Prima della partenza delle giornate, delle tappe a orario fisso e negli spostamenti'**
  String get channelRemindersDescription;

  /// No description provided for @deviceSection.
  ///
  /// In it, this message translates to:
  /// **'Notifiche sul telefono'**
  String get deviceSection;

  /// No description provided for @deviceGroupTitle.
  ///
  /// In it, this message translates to:
  /// **'Notifiche del gruppo'**
  String get deviceGroupTitle;

  /// No description provided for @deviceGroupBody.
  ///
  /// In it, this message translates to:
  /// **'Modifiche, spese e proposte dei compagni di viaggio, appena succedono, anche con l’app chiusa.'**
  String get deviceGroupBody;

  /// No description provided for @deviceSectionBrowser.
  ///
  /// In it, this message translates to:
  /// **'Notifiche nel browser'**
  String get deviceSectionBrowser;

  /// No description provided for @browserGroupBody.
  ///
  /// In it, this message translates to:
  /// **'Modifiche, spese e proposte dei compagni di viaggio, appena succedono, anche con la scheda chiusa (finché il browser è aperto).'**
  String get browserGroupBody;

  /// No description provided for @pushUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Non attive su questo server: le notifiche restano nell’elenco dell’app.'**
  String get pushUnavailable;

  /// No description provided for @pushRefused.
  ///
  /// In it, this message translates to:
  /// **'Il browser non permette a questo sito di mostrare notifiche: si consentono dalle impostazioni del sito.'**
  String get pushRefused;

  /// No description provided for @deviceRemindersTitle.
  ///
  /// In it, this message translates to:
  /// **'Promemoria di tappe e spostamenti'**
  String get deviceRemindersTitle;

  /// No description provided for @deviceRemindersBody.
  ///
  /// In it, this message translates to:
  /// **'Prima della partenza di ogni giornata, prima di mettersi in strada verso le tappe a orario fisso e negli spostamenti (quando uscire, navetta, imbarco, check-in), nei prossimi 7 giorni.'**
  String get deviceRemindersBody;

  /// No description provided for @deviceLead.
  ///
  /// In it, this message translates to:
  /// **'Anticipo'**
  String get deviceLead;

  /// No description provided for @deviceLeadMinutes.
  ///
  /// In it, this message translates to:
  /// **'{minutes} min'**
  String deviceLeadMinutes(int minutes);

  /// No description provided for @devicePermissionDenied.
  ///
  /// In it, this message translates to:
  /// **'Android non permette all’app di mostrare notifiche.'**
  String get devicePermissionDenied;

  /// No description provided for @devicePermissionAllow.
  ///
  /// In it, this message translates to:
  /// **'Consenti'**
  String get devicePermissionAllow;

  /// No description provided for @deviceExactDenied.
  ///
  /// In it, this message translates to:
  /// **'Senza il permesso per gli orari precisi i promemoria possono arrivare con qualche minuto di ritardo.'**
  String get deviceExactDenied;

  /// No description provided for @deviceExactAllow.
  ///
  /// In it, this message translates to:
  /// **'Orari precisi'**
  String get deviceExactAllow;

  /// No description provided for @tripSectionToday.
  ///
  /// In it, this message translates to:
  /// **'Oggi'**
  String get tripSectionToday;

  /// No description provided for @tripsInProgress.
  ///
  /// In it, this message translates to:
  /// **'In corso'**
  String get tripsInProgress;

  /// No description provided for @todayHeading.
  ///
  /// In it, this message translates to:
  /// **'Oggi, {date}'**
  String todayHeading(String date);

  /// No description provided for @todayNotInProgressTitle.
  ///
  /// In it, this message translates to:
  /// **'Il viaggio non è in corso'**
  String get todayNotInProgressTitle;

  /// No description provided for @todayNotInProgressBody.
  ///
  /// In it, this message translates to:
  /// **'Questa vista serve durante il viaggio, nelle sue date.'**
  String get todayNotInProgressBody;

  /// No description provided for @todayFreeTitle.
  ///
  /// In it, this message translates to:
  /// **'Giornata libera'**
  String get todayFreeTitle;

  /// No description provided for @todayFreeBody.
  ///
  /// In it, this message translates to:
  /// **'Oggi non ci sono tappe in programma.'**
  String get todayFreeBody;

  /// No description provided for @todayFinishedTitle.
  ///
  /// In it, this message translates to:
  /// **'Tappe di oggi finite'**
  String get todayFinishedTitle;

  /// No description provided for @todayFinishedBody.
  ///
  /// In it, this message translates to:
  /// **'L’ultima era {name}.'**
  String todayFinishedBody(String name);

  /// No description provided for @todayYouAreAt.
  ///
  /// In it, this message translates to:
  /// **'Siete qui'**
  String get todayYouAreAt;

  /// No description provided for @todayUntil.
  ///
  /// In it, this message translates to:
  /// **'fino alle {time}'**
  String todayUntil(String time);

  /// No description provided for @todayFirstStop.
  ///
  /// In it, this message translates to:
  /// **'Prima tappa'**
  String get todayFirstStop;

  /// No description provided for @todayNextStop.
  ///
  /// In it, this message translates to:
  /// **'Prossima tappa'**
  String get todayNextStop;

  /// No description provided for @todayLeaveAt.
  ///
  /// In it, this message translates to:
  /// **'Partite alle {time}'**
  String todayLeaveAt(String time);

  /// No description provided for @todayArriveAt.
  ///
  /// In it, this message translates to:
  /// **'arrivo alle {time}'**
  String todayArriveAt(String time);

  /// No description provided for @todayLeaveIn.
  ///
  /// In it, this message translates to:
  /// **'tra {duration}'**
  String todayLeaveIn(String duration);

  /// No description provided for @todayLeaveNowHint.
  ///
  /// In it, this message translates to:
  /// **'è ora di partire'**
  String get todayLeaveNowHint;

  /// No description provided for @todayLeaveLate.
  ///
  /// In it, this message translates to:
  /// **'già {duration} di ritardo'**
  String todayLeaveLate(String duration);

  /// No description provided for @todayNavigate.
  ///
  /// In it, this message translates to:
  /// **'Naviga'**
  String get todayNavigate;

  /// No description provided for @todayLeavingNow.
  ///
  /// In it, this message translates to:
  /// **'Partiamo adesso'**
  String get todayLeavingNow;

  /// No description provided for @todayLate.
  ///
  /// In it, this message translates to:
  /// **'Siamo in ritardo'**
  String get todayLate;

  /// No description provided for @todayLateBy.
  ///
  /// In it, this message translates to:
  /// **'+{minutes} min'**
  String todayLateBy(int minutes);

  /// No description provided for @todayLateOther.
  ///
  /// In it, this message translates to:
  /// **'Altro…'**
  String get todayLateOther;

  /// No description provided for @todayLateDialogTitle.
  ///
  /// In it, this message translates to:
  /// **'Di quanto siete in ritardo?'**
  String get todayLateDialogTitle;

  /// No description provided for @todayLateDialogLabel.
  ///
  /// In it, this message translates to:
  /// **'Minuti di ritardo'**
  String get todayLateDialogLabel;

  /// No description provided for @todayOnTime.
  ///
  /// In it, this message translates to:
  /// **'Siamo in orario'**
  String get todayOnTime;

  /// No description provided for @todayDelayUpdated.
  ///
  /// In it, this message translates to:
  /// **'Orari aggiornati per tutto il gruppo.'**
  String get todayDelayUpdated;

  /// No description provided for @todayRest.
  ///
  /// In it, this message translates to:
  /// **'La giornata'**
  String get todayRest;

  /// No description provided for @todayOpenPlan.
  ///
  /// In it, this message translates to:
  /// **'Programma'**
  String get todayOpenPlan;

  /// No description provided for @todayBackAt.
  ///
  /// In it, this message translates to:
  /// **'Rientro a {place} alle {time}'**
  String todayBackAt(String place, String time);

  /// No description provided for @delayLate.
  ///
  /// In it, this message translates to:
  /// **'In ritardo di {duration}'**
  String delayLate(String duration);

  /// No description provided for @delayEarly.
  ///
  /// In it, this message translates to:
  /// **'In anticipo di {duration}'**
  String delayEarly(String duration);

  /// No description provided for @delayHint.
  ///
  /// In it, this message translates to:
  /// **'Orari spostati per tutto il gruppo da {stop} in poi.'**
  String delayHint(String stop);

  /// No description provided for @navigateFailed.
  ///
  /// In it, this message translates to:
  /// **'Non c’è un’app per le indicazioni.'**
  String get navigateFailed;

  /// No description provided for @offlineDelaySet.
  ///
  /// In it, this message translates to:
  /// **'Ritardo di {duration}'**
  String offlineDelaySet(String duration);

  /// No description provided for @offlineDelayCleared.
  ///
  /// In it, this message translates to:
  /// **'In orario'**
  String get offlineDelayCleared;

  /// No description provided for @historyTitle.
  ///
  /// In it, this message translates to:
  /// **'Cronologia'**
  String get historyTitle;

  /// No description provided for @historyAll.
  ///
  /// In it, this message translates to:
  /// **'Modifiche'**
  String get historyAll;

  /// No description provided for @historyDeletedStops.
  ///
  /// In it, this message translates to:
  /// **'Tappe eliminate'**
  String get historyDeletedStops;

  /// No description provided for @historyYou.
  ///
  /// In it, this message translates to:
  /// **'Tu'**
  String get historyYou;

  /// No description provided for @historyBy.
  ///
  /// In it, this message translates to:
  /// **'{who}, {time}'**
  String historyBy(String who, String time);

  /// No description provided for @historyWithSubject.
  ///
  /// In it, this message translates to:
  /// **'{label}: {subject}'**
  String historyWithSubject(String label, String subject);

  /// No description provided for @historyEmpty.
  ///
  /// In it, this message translates to:
  /// **'Ancora nessuna modifica: qui si vede chi cambia il viaggio, che cosa e quando.'**
  String get historyEmpty;

  /// No description provided for @historyDeletedIntro.
  ///
  /// In it, this message translates to:
  /// **'Una tappa eliminata si recupera per 30 giorni, con voti, spese, documenti e foto.'**
  String get historyDeletedIntro;

  /// No description provided for @historyDeletedEmpty.
  ///
  /// In it, this message translates to:
  /// **'Nessuna tappa eliminata negli ultimi 30 giorni.'**
  String get historyDeletedEmpty;

  /// No description provided for @historyRestore.
  ///
  /// In it, this message translates to:
  /// **'Recupera'**
  String get historyRestore;

  /// No description provided for @historyRestoreWhere.
  ///
  /// In it, this message translates to:
  /// **'In quale giornata?'**
  String get historyRestoreWhere;

  /// No description provided for @historyRestoreOffline.
  ///
  /// In it, this message translates to:
  /// **'Per recuperare una tappa serve la connessione.'**
  String get historyRestoreOffline;

  /// No description provided for @historyDayGone.
  ///
  /// In it, this message translates to:
  /// **'La sua giornata non c’è più'**
  String get historyDayGone;

  /// No description provided for @historyDeletedBy.
  ///
  /// In it, this message translates to:
  /// **'Eliminata da {who}, {when}'**
  String historyDeletedBy(String who, String when);

  /// No description provided for @historyDeletedByYou.
  ///
  /// In it, this message translates to:
  /// **'Eliminata da te, {when}'**
  String historyDeletedByYou(String when);

  /// No description provided for @historyDaysLeft.
  ///
  /// In it, this message translates to:
  /// **'{days, plural, =1{Si recupera ancora per un giorno} other{Si recupera ancora per {days} giorni}}'**
  String historyDaysLeft(int days);

  /// No description provided for @stopRestored.
  ///
  /// In it, this message translates to:
  /// **'“{name}” è di nuovo nel programma.'**
  String stopRestored(String name);

  /// No description provided for @commonUndo.
  ///
  /// In it, this message translates to:
  /// **'Annulla'**
  String get commonUndo;

  /// No description provided for @historyTrip.
  ///
  /// In it, this message translates to:
  /// **'Dati del viaggio modificati'**
  String get historyTrip;

  /// No description provided for @historyJourneyDefaults.
  ///
  /// In it, this message translates to:
  /// **'Anticipi degli spostamenti modificati'**
  String get historyJourneyDefaults;

  /// No description provided for @historyOther.
  ///
  /// In it, this message translates to:
  /// **'Viaggio modificato'**
  String get historyOther;

  /// No description provided for @historyMember.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Partecipante aggiunto} deleted{Partecipante tolto} left{Uscita dal viaggio} other{Ruolo cambiato}}'**
  String historyMember(String action);

  /// No description provided for @historyProposal.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Proposta aggiunta} deleted{Proposta eliminata} other{Proposta modificata}}'**
  String historyProposal(String action);

  /// No description provided for @historyDay.
  ///
  /// In it, this message translates to:
  /// **'{action, select, reordered{Ordine delle tappe cambiato} swapped{Giornate scambiate} other{Giornata modificata}}'**
  String historyDay(String action);

  /// No description provided for @historyStop.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Tappa aggiunta} deleted{Tappa eliminata} restored{Tappa recuperata} moved{Tappa spostata in un’altra giornata} other{Tappa modificata}}'**
  String historyStop(String action);

  /// No description provided for @historyLodging.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Pernottamento aggiunto} deleted{Pernottamento eliminato} other{Pernottamento modificato}}'**
  String historyLodging(String action);

  /// No description provided for @historyJourney.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Spostamento aggiunto} deleted{Spostamento eliminato} other{Spostamento modificato}}'**
  String historyJourney(String action);

  /// No description provided for @historyExpense.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Spesa aggiunta} deleted{Spesa eliminata} other{Spesa modificata}}'**
  String historyExpense(String action);

  /// No description provided for @historyAttachment.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Documento aggiunto} deleted{Documento eliminato} other{Documento modificato}}'**
  String historyAttachment(String action);

  /// No description provided for @historyChecklist.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{Voce aggiunta alle liste} deleted{Voce tolta dalle liste} other{Voce delle liste modificata}}'**
  String historyChecklist(String action);

  /// No description provided for @historyChecklistMany.
  ///
  /// In it, this message translates to:
  /// **'{action, select, added{{count} voci aggiunte alle liste} other{{count} voci delle liste modificate}}'**
  String historyChecklistMany(int count, String action);

  /// No description provided for @historyBudget.
  ///
  /// In it, this message translates to:
  /// **'{action, select, deleted{Budget previsto tolto} other{Budget previsto modificato}}'**
  String historyBudget(String action);

  /// No description provided for @tripMenuTransfers.
  ///
  /// In it, this message translates to:
  /// **'Spostamenti'**
  String get tripMenuTransfers;

  /// No description provided for @transfersIntro.
  ///
  /// In it, this message translates to:
  /// **'Spostamenti porta a porta: dall’alloggio (o da casa) all’arrivo, con taxi, voli, treni, auto e parcheggi. Nel programma ogni spostamento sta tra le tappe della sua giornata.'**
  String get transfersIntro;

  /// No description provided for @transfersNone.
  ///
  /// In it, this message translates to:
  /// **'Ancora nessuno spostamento'**
  String get transfersNone;

  /// No description provided for @transfersAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi spostamento'**
  String get transfersAdd;

  /// No description provided for @transferNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo spostamento'**
  String get transferNew;

  /// No description provided for @transferEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica spostamento'**
  String get transferEdit;

  /// No description provided for @transferFrom.
  ///
  /// In it, this message translates to:
  /// **'Partenza da'**
  String get transferFrom;

  /// No description provided for @transferTo.
  ///
  /// In it, this message translates to:
  /// **'Arrivo a'**
  String get transferTo;

  /// No description provided for @transferPickPlace.
  ///
  /// In it, this message translates to:
  /// **'Scegli il luogo'**
  String get transferPickPlace;

  /// No description provided for @transferPickPlaceHint.
  ///
  /// In it, this message translates to:
  /// **'Stazione, aeroporto, porto…'**
  String get transferPickPlaceHint;

  /// No description provided for @transferWhereFrom.
  ///
  /// In it, this message translates to:
  /// **'Da dove si parte?'**
  String get transferWhereFrom;

  /// No description provided for @transferWhereTo.
  ///
  /// In it, this message translates to:
  /// **'Dove si arriva?'**
  String get transferWhereTo;

  /// No description provided for @transferDepartureDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno di partenza'**
  String get transferDepartureDay;

  /// No description provided for @transferDepartureTime.
  ///
  /// In it, this message translates to:
  /// **'Ora di partenza'**
  String get transferDepartureTime;

  /// No description provided for @transferArrivalDay.
  ///
  /// In it, this message translates to:
  /// **'Giorno di arrivo'**
  String get transferArrivalDay;

  /// No description provided for @transferArrivalTime.
  ///
  /// In it, this message translates to:
  /// **'Ora di arrivo'**
  String get transferArrivalTime;

  /// No description provided for @transferLocalTimes.
  ///
  /// In it, this message translates to:
  /// **'Orari locali di ciascun luogo, come sul biglietto: il fuso si ricava dalla posizione.'**
  String get transferLocalTimes;

  /// No description provided for @transferCarrier.
  ///
  /// In it, this message translates to:
  /// **'Compagnia'**
  String get transferCarrier;

  /// No description provided for @transferNumber.
  ///
  /// In it, this message translates to:
  /// **'Numero'**
  String get transferNumber;

  /// No description provided for @transferBookingCode.
  ///
  /// In it, this message translates to:
  /// **'Codice di prenotazione'**
  String get transferBookingCode;

  /// No description provided for @transferSeats.
  ///
  /// In it, this message translates to:
  /// **'Posti'**
  String get transferSeats;

  /// No description provided for @transferNotes.
  ///
  /// In it, this message translates to:
  /// **'Note'**
  String get transferNotes;

  /// No description provided for @transferPassengers.
  ///
  /// In it, this message translates to:
  /// **'Chi viaggia'**
  String get transferPassengers;

  /// No description provided for @transferPlacesRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli da dove si parte e dove si arriva.'**
  String get transferPlacesRequired;

  /// No description provided for @transferRemoved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” rimosso dagli spostamenti.'**
  String transferRemoved(String name);

  /// No description provided for @transferRoute.
  ///
  /// In it, this message translates to:
  /// **'{from} – {to}'**
  String transferRoute(String from, String to);

  /// No description provided for @transferWhen.
  ///
  /// In it, this message translates to:
  /// **'{date}, {departure} – {arrival}'**
  String transferWhen(String date, String departure, String arrival);

  /// No description provided for @transferLocalTime.
  ///
  /// In it, this message translates to:
  /// **'orari locali'**
  String get transferLocalTime;

  /// No description provided for @transferArrivesAt.
  ///
  /// In it, this message translates to:
  /// **'Arrivo alle {time}'**
  String transferArrivesAt(String time);

  /// No description provided for @transferDepartureLabel.
  ///
  /// In it, this message translates to:
  /// **'Si parte'**
  String get transferDepartureLabel;

  /// No description provided for @transferArrivalLabel.
  ///
  /// In it, this message translates to:
  /// **'Si arriva'**
  String get transferArrivalLabel;

  /// No description provided for @transferBeThereBy.
  ///
  /// In it, this message translates to:
  /// **'Essere lì entro le {time}'**
  String transferBeThereBy(String time);

  /// No description provided for @transferLate.
  ///
  /// In it, this message translates to:
  /// **'Si arriva {duration} dopo l’ora consigliata per lo spostamento'**
  String transferLate(String duration);

  /// No description provided for @transferBooking.
  ///
  /// In it, this message translates to:
  /// **'Prenotazione {code}'**
  String transferBooking(String code);

  /// No description provided for @transferSeatsValue.
  ///
  /// In it, this message translates to:
  /// **'Posti {seats}'**
  String transferSeatsValue(String seats);

  /// No description provided for @transferTravellers.
  ///
  /// In it, this message translates to:
  /// **'Viaggiano: {names}'**
  String transferTravellers(String names);

  /// No description provided for @dayStartsAfterArrival.
  ///
  /// In it, this message translates to:
  /// **'Si comincia alle {time}, dopo l’arrivo'**
  String dayStartsAfterArrival(String time);

  /// No description provided for @anchorTransfer.
  ///
  /// In it, this message translates to:
  /// **'Arrivo dello spostamento'**
  String get anchorTransfer;

  /// No description provided for @docLinkTransfer.
  ///
  /// In it, this message translates to:
  /// **'Tratta: {name}'**
  String docLinkTransfer(String name);

  /// No description provided for @offlineEditTransfer.
  ///
  /// In it, this message translates to:
  /// **'Spostamento {from} – {to} modificato'**
  String offlineEditTransfer(String from, String to);

  /// No description provided for @todayTransfers.
  ///
  /// In it, this message translates to:
  /// **'Spostamenti di oggi'**
  String get todayTransfers;

  /// No description provided for @todayTransferDirections.
  ///
  /// In it, this message translates to:
  /// **'Indicazioni per {place}'**
  String todayTransferDirections(String place);

  /// No description provided for @placesImport.
  ///
  /// In it, this message translates to:
  /// **'Importa luoghi'**
  String get placesImport;

  /// No description provided for @placesImportFromFile.
  ///
  /// In it, this message translates to:
  /// **'Importa da un file'**
  String get placesImportFromFile;

  /// No description provided for @placesImportOffline.
  ///
  /// In it, this message translates to:
  /// **'Serve la connessione per importare i luoghi.'**
  String get placesImportOffline;

  /// No description provided for @placesImportReading.
  ///
  /// In it, this message translates to:
  /// **'Lettura del file…'**
  String get placesImportReading;

  /// No description provided for @placesImportFound.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 luogo nel file} other{{count} luoghi nel file}}'**
  String placesImportFound(int count);

  /// No description provided for @placesImportSkipped.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 elemento ignorato: senza nome o non è un punto.} other{{count} elementi ignorati: senza nome o non sono punti.}}'**
  String placesImportSkipped(int count);

  /// No description provided for @placesImportGeocodingUnavailable.
  ///
  /// In it, this message translates to:
  /// **'La ricerca dei luoghi non risponde: quelli senza posizione non si possono importare adesso.'**
  String get placesImportGeocodingUnavailable;

  /// No description provided for @placesImportGeocodingLimit.
  ///
  /// In it, this message translates to:
  /// **'Solo i primi 50 luoghi senza posizione sono stati cercati per nome.'**
  String get placesImportGeocodingLimit;

  /// No description provided for @placesImportToCheckHint.
  ///
  /// In it, this message translates to:
  /// **'\"Da controllare\": posizione trovata cercando il nome, verificala dopo l’importazione.'**
  String get placesImportToCheckHint;

  /// No description provided for @placesImportStatusNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo'**
  String get placesImportStatusNew;

  /// No description provided for @placesImportStatusSaved.
  ///
  /// In it, this message translates to:
  /// **'Già salvato'**
  String get placesImportStatusSaved;

  /// No description provided for @placesImportStatusRepeated.
  ///
  /// In it, this message translates to:
  /// **'Ripetuto nel file'**
  String get placesImportStatusRepeated;

  /// No description provided for @placesImportStatusToCheck.
  ///
  /// In it, this message translates to:
  /// **'Da controllare'**
  String get placesImportStatusToCheck;

  /// No description provided for @placesImportStatusNoLocation.
  ///
  /// In it, this message translates to:
  /// **'Senza posizione'**
  String get placesImportStatusNoLocation;

  /// No description provided for @placesImportCollection.
  ///
  /// In it, this message translates to:
  /// **'Collezione'**
  String get placesImportCollection;

  /// No description provided for @placesImportNewCollection.
  ///
  /// In it, this message translates to:
  /// **'Nuova collezione'**
  String get placesImportNewCollection;

  /// No description provided for @placesImportCollectionName.
  ///
  /// In it, this message translates to:
  /// **'Nome della nuova collezione'**
  String get placesImportCollectionName;

  /// No description provided for @placesImportTags.
  ///
  /// In it, this message translates to:
  /// **'Tag da aggiungere (separati da virgole)'**
  String get placesImportTags;

  /// No description provided for @placesImportGroupsHint.
  ///
  /// In it, this message translates to:
  /// **'Le cartelle del file diventano tag.'**
  String get placesImportGroupsHint;

  /// No description provided for @placesImportAll.
  ///
  /// In it, this message translates to:
  /// **'Tutti'**
  String get placesImportAll;

  /// No description provided for @placesImportNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuno'**
  String get placesImportNone;

  /// No description provided for @placesImportButton.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{Importa} =1{Importa 1 luogo} other{Importa {count} luoghi}}'**
  String placesImportButton(int count);

  /// No description provided for @placesImportDone.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 luogo importato.} other{{count} luoghi importati.}}'**
  String placesImportDone(int count);

  /// No description provided for @stopVisited.
  ///
  /// In it, this message translates to:
  /// **'Ci siamo stati'**
  String get stopVisited;

  /// No description provided for @stopVisitedUndo.
  ///
  /// In it, this message translates to:
  /// **'Togli “ci siamo stati”'**
  String get stopVisitedUndo;

  /// No description provided for @stopVisitedHint.
  ///
  /// In it, this message translates to:
  /// **'La spunta vale per tutto il gruppo.'**
  String get stopVisitedHint;

  /// No description provided for @stopVisitedBy.
  ///
  /// In it, this message translates to:
  /// **'Segnato da {name}, {when}'**
  String stopVisitedBy(String name, String when);

  /// No description provided for @stopVisitedViewer.
  ///
  /// In it, this message translates to:
  /// **'Chi modifica il viaggio segna le tappe in cui siete stati.'**
  String get stopVisitedViewer;

  /// No description provided for @stopReviews.
  ///
  /// In it, this message translates to:
  /// **'Voti e commenti'**
  String get stopReviews;

  /// No description provided for @reviewYours.
  ///
  /// In it, this message translates to:
  /// **'Il tuo voto'**
  String get reviewYours;

  /// No description provided for @reviewStars.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 stella} other{{count} stelle}}'**
  String reviewStars(int count);

  /// No description provided for @reviewComment.
  ///
  /// In it, this message translates to:
  /// **'Una frase (facoltativa)'**
  String get reviewComment;

  /// No description provided for @reviewRemove.
  ///
  /// In it, this message translates to:
  /// **'Togli il voto'**
  String get reviewRemove;

  /// No description provided for @reviewGroup.
  ///
  /// In it, this message translates to:
  /// **'Voti del gruppo'**
  String get reviewGroup;

  /// No description provided for @reviewNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuno ha ancora votato questa tappa.'**
  String get reviewNone;

  /// No description provided for @reviewErrRating.
  ///
  /// In it, this message translates to:
  /// **'Scegli da 1 a 5 stelle.'**
  String get reviewErrRating;

  /// No description provided for @reviewSaved.
  ///
  /// In it, this message translates to:
  /// **'Voto salvato'**
  String get reviewSaved;

  /// No description provided for @ratingSummary.
  ///
  /// In it, this message translates to:
  /// **'{average} su 5 · {count, plural, =1{1 voto} other{{count} voti}}'**
  String ratingSummary(String average, int count);

  /// No description provided for @diaryTitle.
  ///
  /// In it, this message translates to:
  /// **'Diario'**
  String get diaryTitle;

  /// No description provided for @diaryWrite.
  ///
  /// In it, this message translates to:
  /// **'Scrivi nel diario'**
  String get diaryWrite;

  /// No description provided for @diaryEmpty.
  ///
  /// In it, this message translates to:
  /// **'Ancora niente: com’è andata?'**
  String get diaryEmpty;

  /// No description provided for @diaryNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce del diario'**
  String get diaryNew;

  /// No description provided for @diaryEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica la voce'**
  String get diaryEdit;

  /// No description provided for @diaryText.
  ///
  /// In it, this message translates to:
  /// **'Com’è andata?'**
  String get diaryText;

  /// No description provided for @diaryDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina la voce'**
  String get diaryDelete;

  /// No description provided for @diaryDeleted.
  ///
  /// In it, this message translates to:
  /// **'Voce del diario eliminata'**
  String get diaryDeleted;

  /// No description provided for @diaryErrText.
  ///
  /// In it, this message translates to:
  /// **'Scrivi qualcosa.'**
  String get diaryErrText;

  /// No description provided for @diaryEdited.
  ///
  /// In it, this message translates to:
  /// **'modificata'**
  String get diaryEdited;

  /// No description provided for @diaryEntryActions.
  ///
  /// In it, this message translates to:
  /// **'Azioni sulla voce'**
  String get diaryEntryActions;

  /// No description provided for @placeVisitedIn.
  ///
  /// In it, this message translates to:
  /// **'Ci siete stati: {when}, {trip}'**
  String placeVisitedIn(String when, String trip);

  /// No description provided for @placeVisitedMore.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{ e un altro viaggio} other{ e altri {count} viaggi}}'**
  String placeVisitedMore(int count);

  /// No description provided for @notifDiaryAdded.
  ///
  /// In it, this message translates to:
  /// **'{actor} {count, plural, =1{ha scritto nel diario} other{ha scritto {count} voci nel diario}}'**
  String notifDiaryAdded(String actor, int count);

  /// No description provided for @offlineVisitStop.
  ///
  /// In it, this message translates to:
  /// **'“{name}”: ci siamo stati'**
  String offlineVisitStop(String name);

  /// No description provided for @offlineUnvisitStop.
  ///
  /// In it, this message translates to:
  /// **'“{name}”: spunta tolta'**
  String offlineUnvisitStop(String name);

  /// No description provided for @offlineReviewStop.
  ///
  /// In it, this message translates to:
  /// **'Voto a “{name}”'**
  String offlineReviewStop(String name);

  /// No description provided for @offlineDeleteReview.
  ///
  /// In it, this message translates to:
  /// **'Voto tolto da “{name}”'**
  String offlineDeleteReview(String name);

  /// No description provided for @offlineNewDiaryEntry.
  ///
  /// In it, this message translates to:
  /// **'Nuova voce del diario'**
  String get offlineNewDiaryEntry;

  /// No description provided for @offlineEditDiaryEntry.
  ///
  /// In it, this message translates to:
  /// **'Voce del diario modificata'**
  String get offlineEditDiaryEntry;

  /// No description provided for @offlineDeleteDiaryEntry.
  ///
  /// In it, this message translates to:
  /// **'Voce del diario eliminata'**
  String get offlineDeleteDiaryEntry;

  /// No description provided for @widgetSignedOut.
  ///
  /// In it, this message translates to:
  /// **'Accedi per vedere i tuoi viaggi'**
  String get widgetSignedOut;

  /// No description provided for @widgetOpenApp.
  ///
  /// In it, this message translates to:
  /// **'Tocca per aprire l’app'**
  String get widgetOpenApp;

  /// No description provided for @widgetNextTrip.
  ///
  /// In it, this message translates to:
  /// **'Prossimo viaggio'**
  String get widgetNextTrip;

  /// No description provided for @widgetTomorrow.
  ///
  /// In it, this message translates to:
  /// **'domani'**
  String get widgetTomorrow;

  /// No description provided for @widgetInDays.
  ///
  /// In it, this message translates to:
  /// **'tra {days} giorni'**
  String widgetInDays(int days);

  /// No description provided for @widgetNoTrips.
  ///
  /// In it, this message translates to:
  /// **'Nessun viaggio in programma'**
  String get widgetNoTrips;

  /// No description provided for @widgetThen.
  ///
  /// In it, this message translates to:
  /// **'Poi {name}'**
  String widgetThen(String name);

  /// No description provided for @widgetTimeDeparts.
  ///
  /// In it, this message translates to:
  /// **'parte'**
  String get widgetTimeDeparts;

  /// No description provided for @widgetTimeUntil.
  ///
  /// In it, this message translates to:
  /// **'fino alle'**
  String get widgetTimeUntil;

  /// No description provided for @widgetTimeLeave.
  ///
  /// In it, this message translates to:
  /// **'partenza'**
  String get widgetTimeLeave;

  /// No description provided for @widgetTimeArrive.
  ///
  /// In it, this message translates to:
  /// **'arrivo'**
  String get widgetTimeArrive;

  /// No description provided for @nearbyTitle.
  ///
  /// In it, this message translates to:
  /// **'Qui vicino'**
  String get nearbyTitle;

  /// No description provided for @nearbyAround.
  ///
  /// In it, this message translates to:
  /// **'Intorno a {name}'**
  String nearbyAround(String name);

  /// No description provided for @nearbyAroundAt.
  ///
  /// In it, this message translates to:
  /// **'Intorno a {name}, {date} alle {time}'**
  String nearbyAroundAt(String name, String date, String time);

  /// No description provided for @nearbyMyPosition.
  ///
  /// In it, this message translates to:
  /// **'La mia posizione'**
  String get nearbyMyPosition;

  /// No description provided for @nearbyMyPositionNow.
  ///
  /// In it, this message translates to:
  /// **'Intorno a te, adesso'**
  String get nearbyMyPositionNow;

  /// No description provided for @nearbyLocating.
  ///
  /// In it, this message translates to:
  /// **'Cerco la tua posizione…'**
  String get nearbyLocating;

  /// No description provided for @nearbyLocationDenied.
  ///
  /// In it, this message translates to:
  /// **'Senza il permesso della posizione si può cercare solo intorno alle tappe e ai pernottamenti.'**
  String get nearbyLocationDenied;

  /// No description provided for @nearbyLocationOff.
  ///
  /// In it, this message translates to:
  /// **'La posizione del dispositivo è spenta.'**
  String get nearbyLocationOff;

  /// No description provided for @nearbyLocationFailed.
  ///
  /// In it, this message translates to:
  /// **'Non riesco a trovare la tua posizione.'**
  String get nearbyLocationFailed;

  /// No description provided for @nearbyLocationNote.
  ///
  /// In it, this message translates to:
  /// **'La posizione si legge una volta sola per questa ricerca: non viene salvata né condivisa.'**
  String get nearbyLocationNote;

  /// No description provided for @nearbyOnlyOpen.
  ///
  /// In it, this message translates to:
  /// **'Solo aperti'**
  String get nearbyOnlyOpen;

  /// No description provided for @nearbyOffline.
  ///
  /// In it, this message translates to:
  /// **'Sei offline: la ricerca dei luoghi vicini richiede la connessione.'**
  String get nearbyOffline;

  /// No description provided for @nearbyNone.
  ///
  /// In it, this message translates to:
  /// **'Niente di questo tipo entro {distance}.'**
  String nearbyNone(String distance);

  /// No description provided for @nearbyNoneOpen.
  ///
  /// In it, this message translates to:
  /// **'Nessun luogo risulta aperto: gli orari si conoscono solo per alcuni luoghi. Prova senza il filtro.'**
  String get nearbyNoneOpen;

  /// No description provided for @nearbyWalk.
  ///
  /// In it, this message translates to:
  /// **'{distance} · {minutes} min a piedi'**
  String nearbyWalk(String distance, String minutes);

  /// No description provided for @nearbyOpen.
  ///
  /// In it, this message translates to:
  /// **'Aperto'**
  String get nearbyOpen;

  /// No description provided for @nearbyOpenUntil.
  ///
  /// In it, this message translates to:
  /// **'Aperto fino alle {time}'**
  String nearbyOpenUntil(String time);

  /// No description provided for @nearbyOpensAt.
  ///
  /// In it, this message translates to:
  /// **'Apre alle {time}'**
  String nearbyOpensAt(String time);

  /// No description provided for @nearbyClosed.
  ///
  /// In it, this message translates to:
  /// **'Chiuso'**
  String get nearbyClosed;

  /// No description provided for @nearbyClosedToday.
  ///
  /// In it, this message translates to:
  /// **'Chiuso tutto il giorno'**
  String get nearbyClosedToday;

  /// No description provided for @nearbyHoursUnknown.
  ///
  /// In it, this message translates to:
  /// **'Orari non noti'**
  String get nearbyHoursUnknown;

  /// No description provided for @nearbyAddStop.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi come tappa'**
  String get nearbyAddStop;

  /// No description provided for @nearbyAddStopAfter.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi dopo “{name}”'**
  String nearbyAddStopAfter(String name);

  /// No description provided for @nearbySave.
  ///
  /// In it, this message translates to:
  /// **'Salva nei luoghi'**
  String get nearbySave;

  /// No description provided for @nearbySaved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” salvato nei luoghi.'**
  String nearbySaved(String name);

  /// No description provided for @nearbyStopAdded.
  ///
  /// In it, this message translates to:
  /// **'“{name}” aggiunto alla giornata.'**
  String nearbyStopAdded(String name);

  /// No description provided for @nearbyMore.
  ///
  /// In it, this message translates to:
  /// **'Altre azioni'**
  String get nearbyMore;

  /// No description provided for @nearbyCatRestaurants.
  ///
  /// In it, this message translates to:
  /// **'Ristoranti'**
  String get nearbyCatRestaurants;

  /// No description provided for @nearbyCatCafes.
  ///
  /// In it, this message translates to:
  /// **'Bar e caffè'**
  String get nearbyCatCafes;

  /// No description provided for @nearbyCatIceCream.
  ///
  /// In it, this message translates to:
  /// **'Gelaterie'**
  String get nearbyCatIceCream;

  /// No description provided for @nearbyCatSupermarkets.
  ///
  /// In it, this message translates to:
  /// **'Supermercati'**
  String get nearbyCatSupermarkets;

  /// No description provided for @nearbyCatPharmacies.
  ///
  /// In it, this message translates to:
  /// **'Farmacie'**
  String get nearbyCatPharmacies;

  /// No description provided for @nearbyCatToilets.
  ///
  /// In it, this message translates to:
  /// **'Bagni pubblici'**
  String get nearbyCatToilets;

  /// No description provided for @nearbyCatAtms.
  ///
  /// In it, this message translates to:
  /// **'Bancomat'**
  String get nearbyCatAtms;

  /// No description provided for @nearbyCatTransit.
  ///
  /// In it, this message translates to:
  /// **'Fermate dei mezzi'**
  String get nearbyCatTransit;

  /// No description provided for @nearbyCatParking.
  ///
  /// In it, this message translates to:
  /// **'Parcheggi'**
  String get nearbyCatParking;

  /// No description provided for @nearbyCatSights.
  ///
  /// In it, this message translates to:
  /// **'Musei e attrazioni'**
  String get nearbyCatSights;

  /// No description provided for @nearbyUnnamedToilet.
  ///
  /// In it, this message translates to:
  /// **'Bagno pubblico'**
  String get nearbyUnnamedToilet;

  /// No description provided for @nearbyUnnamedAtm.
  ///
  /// In it, this message translates to:
  /// **'Bancomat'**
  String get nearbyUnnamedAtm;

  /// No description provided for @nearbyUnnamedParking.
  ///
  /// In it, this message translates to:
  /// **'Parcheggio'**
  String get nearbyUnnamedParking;

  /// No description provided for @nearbyUnnamed.
  ///
  /// In it, this message translates to:
  /// **'Senza nome'**
  String get nearbyUnnamed;

  /// No description provided for @weatherRainFrom.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Pioggia dalle {time} sulla tappa all’aperto} other{Pioggia dalle {time} su {count} tappe all’aperto}}'**
  String weatherRainFrom(int count, String time);

  /// No description provided for @stopRain.
  ///
  /// In it, this message translates to:
  /// **'Pioggia {percent}% dalle {time}'**
  String stopRain(int percent, String time);

  /// No description provided for @stopOutdoor.
  ///
  /// In it, this message translates to:
  /// **'All’aperto'**
  String get stopOutdoor;

  /// No description provided for @stopOutdoorHint.
  ///
  /// In it, this message translates to:
  /// **'Serve per gli avvisi di pioggia. Parchi e panorami lo sono già.'**
  String get stopOutdoorHint;

  /// No description provided for @rainSheetTitle.
  ///
  /// In it, this message translates to:
  /// **'Pioggia prevista'**
  String get rainSheetTitle;

  /// No description provided for @rainSheetStops.
  ///
  /// In it, this message translates to:
  /// **'Tappe all’aperto sotto la pioggia'**
  String get rainSheetStops;

  /// No description provided for @rainSheetDryDays.
  ///
  /// In it, this message translates to:
  /// **'Giornate vicine senza pioggia'**
  String get rainSheetDryDays;

  /// No description provided for @rainSheetNoDryDays.
  ///
  /// In it, this message translates to:
  /// **'Nelle previsioni non ci sono giornate vicine senza pioggia. Puoi spostare le singole tappe dal loro menu.'**
  String get rainSheetNoDryDays;

  /// No description provided for @rainSheetSource.
  ///
  /// In it, this message translates to:
  /// **'Previsione oraria nelle ore della visita, da {source}'**
  String rainSheetSource(String source);

  /// No description provided for @daySwap.
  ///
  /// In it, this message translates to:
  /// **'Scambia con un’altra giornata'**
  String get daySwap;

  /// No description provided for @daySwapChoose.
  ///
  /// In it, this message translates to:
  /// **'Con quale giornata?'**
  String get daySwapChoose;

  /// No description provided for @daySwapTitle.
  ///
  /// In it, this message translates to:
  /// **'Scambiare le giornate?'**
  String get daySwapTitle;

  /// No description provided for @daySwapBody.
  ///
  /// In it, this message translates to:
  /// **'Il programma di {from} passa a {to} e viceversa: tappe, titolo, note e ora di partenza. Pernottamenti, spostamenti, diario e spese restano alla loro data.'**
  String daySwapBody(String from, String to);

  /// No description provided for @daySwapFixedTimes.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Una tappa ha un orario fisso (una prenotazione?): controlla che valga anche nell’altro giorno.} other{{count} tappe hanno un orario fisso (prenotazioni?): controlla che valgano anche nell’altro giorno.}}'**
  String daySwapFixedTimes(int count);

  /// No description provided for @daySwapConfirm.
  ///
  /// In it, this message translates to:
  /// **'Scambia'**
  String get daySwapConfirm;

  /// No description provided for @daySwapDone.
  ///
  /// In it, this message translates to:
  /// **'Giornate scambiate'**
  String get daySwapDone;

  /// No description provided for @daySwapEmpty.
  ///
  /// In it, this message translates to:
  /// **'Giornata libera'**
  String get daySwapEmpty;

  /// No description provided for @notifRainToday.
  ///
  /// In it, this message translates to:
  /// **'oggi'**
  String get notifRainToday;

  /// No description provided for @notifRainTomorrow.
  ///
  /// In it, this message translates to:
  /// **'domani'**
  String get notifRainTomorrow;

  /// No description provided for @notifRainExpected.
  ///
  /// In it, this message translates to:
  /// **'Pioggia prevista {when} dalle {time}: {count, plural, =1{1 tappa all’aperto} other{{count} tappe all’aperto}}'**
  String notifRainExpected(String when, String time, int count);

  /// No description provided for @calendarFeedTitle.
  ///
  /// In it, this message translates to:
  /// **'Calendario in abbonamento'**
  String get calendarFeedTitle;

  /// No description provided for @calendarFeedButton.
  ///
  /// In it, this message translates to:
  /// **'Calendario in abbonamento'**
  String get calendarFeedButton;

  /// No description provided for @calendarFeedAccountLabel.
  ///
  /// In it, this message translates to:
  /// **'Calendario'**
  String get calendarFeedAccountLabel;

  /// No description provided for @calendarFeedExportHint.
  ///
  /// In it, this message translates to:
  /// **'Tutti i tuoi viaggi, aggiornati da soli quando cambia il programma'**
  String get calendarFeedExportHint;

  /// No description provided for @calendarFeedIntro.
  ///
  /// In it, this message translates to:
  /// **'Un link personale da aggiungere una volta al calendario del telefono o del computer: i tuoi viaggi compaiono lì e si aggiornano da soli quando cambia il programma.'**
  String get calendarFeedIntro;

  /// No description provided for @calendarFeedCreate.
  ///
  /// In it, this message translates to:
  /// **'Crea il link'**
  String get calendarFeedCreate;

  /// No description provided for @calendarFeedGoogle.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi a Google Calendar'**
  String get calendarFeedGoogle;

  /// No description provided for @calendarFeedOpen.
  ///
  /// In it, this message translates to:
  /// **'Apri nel calendario'**
  String get calendarFeedOpen;

  /// No description provided for @calendarFeedHowTitle.
  ///
  /// In it, this message translates to:
  /// **'Come si aggiunge'**
  String get calendarFeedHowTitle;

  /// No description provided for @calendarFeedHowGoogle.
  ///
  /// In it, this message translates to:
  /// **'Google Calendar: dal computer, Altri calendari > + > Da URL, poi incolla il link. Dall’app per Android non si può aggiungere, ma poi il calendario compare anche lì. Google lo aggiorna ogni qualche ora.'**
  String get calendarFeedHowGoogle;

  /// No description provided for @calendarFeedHowApple.
  ///
  /// In it, this message translates to:
  /// **'Apple Calendario: sul Mac File > Nuovo abbonamento a calendario; su iPhone Impostazioni > Calendario > Account > Aggiungi account > Altro > Aggiungi calendario.'**
  String get calendarFeedHowApple;

  /// No description provided for @calendarFeedHowOther.
  ///
  /// In it, this message translates to:
  /// **'Outlook: Aggiungi calendario > Sottoscrivi dal Web. Thunderbird: Nuovo calendario > Sulla rete, formato iCalendar.'**
  String get calendarFeedHowOther;

  /// No description provided for @calendarFeedPrivacy.
  ///
  /// In it, this message translates to:
  /// **'Chi ha il link vede i tuoi viaggi senza entrare: tienilo per te e, se finisce in mani sbagliate, fai un nuovo link. Smette di aggiornarsi se l’account viene bloccato o se non entri nell’app per tre mesi.'**
  String get calendarFeedPrivacy;

  /// No description provided for @calendarFeedRegenerateConfirm.
  ///
  /// In it, this message translates to:
  /// **'Fare un nuovo link? Quello di prima smette di funzionare: andrà sostituito in ogni calendario in cui l’hai aggiunto.'**
  String get calendarFeedRegenerateConfirm;

  /// No description provided for @calendarFeedRevokeConfirm.
  ///
  /// In it, this message translates to:
  /// **'Ritirare il link? I calendari in cui l’hai aggiunto smetteranno di aggiornarsi.'**
  String get calendarFeedRevokeConfirm;

  /// No description provided for @calendarFeedOffline.
  ///
  /// In it, this message translates to:
  /// **'Per gestire il calendario in abbonamento serve la connessione.'**
  String get calendarFeedOffline;

  /// No description provided for @calendarFeedLoadFailed.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile leggere il calendario in abbonamento.'**
  String get calendarFeedLoadFailed;

  /// No description provided for @templatesTitle.
  ///
  /// In it, this message translates to:
  /// **'Liste modello'**
  String get templatesTitle;

  /// No description provided for @templatesAccountLabel.
  ///
  /// In it, this message translates to:
  /// **'Liste modello'**
  String get templatesAccountLabel;

  /// No description provided for @templatesManageButton.
  ///
  /// In it, this message translates to:
  /// **'Gestisci le liste modello'**
  String get templatesManageButton;

  /// No description provided for @templatesUse.
  ///
  /// In it, this message translates to:
  /// **'Usa una lista modello'**
  String get templatesUse;

  /// No description provided for @templatesSaveAs.
  ///
  /// In it, this message translates to:
  /// **'Salva come lista modello'**
  String get templatesSaveAs;

  /// No description provided for @templatesUseHint.
  ///
  /// In it, this message translates to:
  /// **'Le voci che ci sono già nelle liste non si ripetono.'**
  String get templatesUseHint;

  /// No description provided for @templatesEmpty.
  ///
  /// In it, this message translates to:
  /// **'Non hai ancora liste modello. Dalle liste di un viaggio scegli “Salva come lista modello”, oppure creane una nuova.'**
  String get templatesEmpty;

  /// No description provided for @templatesIntro.
  ///
  /// In it, this message translates to:
  /// **'Liste da fare e bagagli da riusare: “Weekend in città”, “Montagna”, “Volo con bagaglio a mano”… Le vedi solo tu.'**
  String get templatesIntro;

  /// No description provided for @templatesTodoCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, one{1 cosa da fare} other{{count} cose da fare}}'**
  String templatesTodoCount(int count);

  /// No description provided for @templatesPackingCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, one{1 voce nei bagagli} other{{count} voci nei bagagli}}'**
  String templatesPackingCount(int count);

  /// No description provided for @templatesAllPresent.
  ///
  /// In it, this message translates to:
  /// **'già tutte nelle liste'**
  String get templatesAllPresent;

  /// No description provided for @templatesApplied.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, one{Aggiunta 1 voce da “{name}”} other{Aggiunte {count} voci da “{name}”}}'**
  String templatesApplied(int count, String name);

  /// No description provided for @templatesNothingToAdd.
  ///
  /// In it, this message translates to:
  /// **'Le voci di “{name}” sono già tutte nelle liste.'**
  String templatesNothingToAdd(String name);

  /// No description provided for @templatesName.
  ///
  /// In it, this message translates to:
  /// **'Nome'**
  String get templatesName;

  /// No description provided for @templatesSaveLists.
  ///
  /// In it, this message translates to:
  /// **'Liste da salvare'**
  String get templatesSaveLists;

  /// No description provided for @templatesSaveNote.
  ///
  /// In it, this message translates to:
  /// **'Si salvano le voci con le note e “per ognuno”. Le scadenze diventano giorni prima della partenza; incaricati e spunte restano nel viaggio.'**
  String get templatesSaveNote;

  /// No description provided for @templatesReplace.
  ///
  /// In it, this message translates to:
  /// **'Sostituisci'**
  String get templatesReplace;

  /// No description provided for @templatesReplaceHint.
  ///
  /// In it, this message translates to:
  /// **'Hai già una lista modello con questo nome: sarà sostituita.'**
  String get templatesReplaceHint;

  /// No description provided for @templatesSaved.
  ///
  /// In it, this message translates to:
  /// **'Lista modello “{name}” salvata'**
  String templatesSaved(String name);

  /// No description provided for @templatesNew.
  ///
  /// In it, this message translates to:
  /// **'Nuovo modello'**
  String get templatesNew;

  /// No description provided for @templatesEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica modello'**
  String get templatesEdit;

  /// No description provided for @templatesDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina la lista modello'**
  String get templatesDelete;

  /// No description provided for @templatesDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare la lista modello “{name}”? I viaggi in cui l’hai usata non cambiano.'**
  String templatesDeleteConfirm(String name);

  /// No description provided for @templatesDeleted.
  ///
  /// In it, this message translates to:
  /// **'Lista modello “{name}” eliminata'**
  String templatesDeleted(String name);

  /// No description provided for @templatesAddItem.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi una voce'**
  String get templatesAddItem;

  /// No description provided for @templatesNoItems.
  ///
  /// In it, this message translates to:
  /// **'Nessuna voce'**
  String get templatesNoItems;

  /// No description provided for @templatesDueDays.
  ///
  /// In it, this message translates to:
  /// **'Scadenza: giorni prima della partenza'**
  String get templatesDueDays;

  /// No description provided for @templatesDueDaysHint.
  ///
  /// In it, this message translates to:
  /// **'Vuoto: nessuna scadenza. 0: il giorno della partenza. Negativo: durante il viaggio.'**
  String get templatesDueDaysHint;

  /// No description provided for @templatesDueBefore.
  ///
  /// In it, this message translates to:
  /// **'{days, plural, =0{Scadenza il giorno della partenza} one{Scadenza 1 giorno prima della partenza} other{Scadenza {days} giorni prima della partenza}}'**
  String templatesDueBefore(int days);

  /// No description provided for @templatesDueAfter.
  ///
  /// In it, this message translates to:
  /// **'{days, plural, one{Scadenza 1 giorno dopo la partenza} other{Scadenza {days} giorni dopo la partenza}}'**
  String templatesDueAfter(int days);

  /// No description provided for @templatesErrName.
  ///
  /// In it, this message translates to:
  /// **'Scrivi il nome della lista modello.'**
  String get templatesErrName;

  /// No description provided for @templatesErrItems.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi almeno una voce.'**
  String get templatesErrItems;

  /// No description provided for @templatesErrLists.
  ///
  /// In it, this message translates to:
  /// **'Scegli almeno una lista con delle voci.'**
  String get templatesErrLists;

  /// No description provided for @templatesErrDays.
  ///
  /// In it, this message translates to:
  /// **'Indica un numero di giorni da -60 a 365.'**
  String get templatesErrDays;

  /// No description provided for @templatesLoadFailed.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile leggere le liste modello.'**
  String get templatesLoadFailed;

  /// No description provided for @offlineAddChecklistItems.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{Lista modello (nessuna voce nuova)} one{1 voce da una lista modello} other{{count} voci da una lista modello}}'**
  String offlineAddChecklistItems(int count);

  /// No description provided for @statusTitle.
  ///
  /// In it, this message translates to:
  /// **'Stato del sistema'**
  String get statusTitle;

  /// No description provided for @statusRecheck.
  ///
  /// In it, this message translates to:
  /// **'Ricontrolla'**
  String get statusRecheck;

  /// No description provided for @statusAllGood.
  ///
  /// In it, this message translates to:
  /// **'Tutto funziona'**
  String get statusAllGood;

  /// No description provided for @statusUnavailable.
  ///
  /// In it, this message translates to:
  /// **'Stato del sistema non disponibile'**
  String get statusUnavailable;

  /// No description provided for @statusUsersCardHint.
  ///
  /// In it, this message translates to:
  /// **'Servizi, spazio su disco, backup e lavori periodici'**
  String get statusUsersCardHint;

  /// No description provided for @statusYes.
  ///
  /// In it, this message translates to:
  /// **'Sì'**
  String get statusYes;

  /// No description provided for @statusNo.
  ///
  /// In it, this message translates to:
  /// **'No'**
  String get statusNo;

  /// No description provided for @statusProblems.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 problema} other{{count} problemi}}'**
  String statusProblems(int count);

  /// No description provided for @statusWarnings.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 avviso} other{{count} avvisi}}'**
  String statusWarnings(int count);

  /// No description provided for @statusCheckedAt.
  ///
  /// In it, this message translates to:
  /// **'Controllato alle {time}'**
  String statusCheckedAt(String time);

  /// No description provided for @statusLatency.
  ///
  /// In it, this message translates to:
  /// **'{ms} ms'**
  String statusLatency(int ms);

  /// No description provided for @statusGroup.
  ///
  /// In it, this message translates to:
  /// **'{group, select, server{Server} access{Accesso} services{Servizi} jobs{Lavori periodici} other{{group}}}'**
  String statusGroup(String group);

  /// No description provided for @statusItem.
  ///
  /// In it, this message translates to:
  /// **'{key, select, api{API di Travel Planner} database{Database} storage{Spazio per i file} databaseBackup{Backup del database} backup{Backup degli allegati} accessBackup{Backup dell’accesso} authelia{Authelia (accesso)} lldap{lldap (utenti e gruppi)} users{Account} valhalla{Percorsi (Valhalla)} otp{Mezzi pubblici (OpenTripPlanner)} photon{Ricerca dei luoghi (Photon)} photonFallback{Ricerca di riserva (Photon)} overpass{Qui vicino (Overpass)} weather{Meteo (Open-Meteo)} exchangeRates{Cambi (BCE)} immich{Foto (Immich)} rainJob{Avvisi di pioggia} folderJob{Cartelle e foto dei viaggi} ratesJob{Scaricamento dei cambi} debtJob{Promemoria dei conti} cleanupJob{Pulizia dei dati vecchi} other{{key}}}'**
  String statusItem(String key);

  /// No description provided for @statusState.
  ///
  /// In it, this message translates to:
  /// **'{state, select, working{Funziona} disabled{Disattivato} notConfigured{Non configurato} unreachable{Non raggiungibile} timeout{Nessuna risposta in tempo} httpError{Risponde con un errore} slow{Risponde lentamente} issuerMismatch{L’emittente non corrisponde all’indirizzo configurato: l’accesso non funziona} linkOnly{Non controllato: c’è solo il link alla sua pagina} pendingMigrations{Aggiornamenti del database in attesa} diskLow{Spazio quasi esaurito} diskCritical{Spazio esaurito o quasi: i caricamenti possono non riuscire} spaceUnknown{Spazio libero non leggibile} backupOld{L’ultimo backup è vecchio} backupMissing{Nessun backup trovato} backupFailed{L’ultimo backup non è riuscito} integrityFailed{Il controllo di integrità del database ha trovato errori} integrityOld{L’ultimo controllo di integrità è vecchio} notRunYet{Non ancora eseguito dall’avvio} jobLate{Fermo: non gira da troppo tempo} jobFailed{L’ultimo giro ha dato errori} other{Stato sconosciuto}}'**
  String statusState(String state);

  /// No description provided for @statusFact.
  ///
  /// In it, this message translates to:
  /// **'{key, select, version{Versione} commit{Commit} environment{Ambiente} startedAt{Avviata} runtime{Runtime} memory{Memoria usata} postgres{PostgreSQL} postgis{PostGIS} databaseSize{Dimensione} lastMigration{Ultima migrazione} pendingMigrations{Migrazioni in attesa} free{Spazio libero} total{Spazio totale} files{File dei viaggi} filesSize{Spazio dei file} lastBackup{Ultimo backup} backupSize{Dimensione dell’ultimo} backups{Backup conservati} lastCheck{Ultimo controllo di integrità} url{Indirizzo} accounts{Account} blocked{Bloccati} recentLogins{Entrati negli ultimi 30 giorni} sessions{Sessioni aperte} rainAlerts{Avvisi di pioggia} lastRates{Cambi più recenti} serviceUser{Utente di servizio} serviceUserAdmin{Utente di servizio amministratore} interval{Intervallo} lastRun{Ultimo giro} lastSuccess{Ultimo giro riuscito} alertsSent{Avvisi inviati nell’ultimo giro} tripsChecked{Viaggi controllati} ratesDays{Giorni di cambi scaricati} failures{Non riusciti} queue{Viaggi in coda} remindersSent{Promemoria inviati nell’ultimo giro} rowsDeleted{Righe cancellate nell’ultimo giro} other{{key}}}'**
  String statusFact(String key);

  /// No description provided for @accountDataLabel.
  ///
  /// In it, this message translates to:
  /// **'I tuoi dati'**
  String get accountDataLabel;

  /// No description provided for @accountExportButton.
  ///
  /// In it, this message translates to:
  /// **'Esporta i miei dati'**
  String get accountExportButton;

  /// No description provided for @accountExportTitle.
  ///
  /// In it, this message translates to:
  /// **'Esporta i miei dati'**
  String get accountExportTitle;

  /// No description provided for @accountExportBody.
  ///
  /// In it, this message translates to:
  /// **'Un archivio ZIP con il profilo, i luoghi salvati, le liste modello, le notifiche e i viaggi a cui partecipi (giornate, tappe, spese, liste, diario), in file JSON leggibili. Ci sono anche gli scontrini, i documenti e le foto originali che hai caricato tu. Con molte foto l’archivio è grande e lo scaricamento può durare qualche minuto.'**
  String get accountExportBody;

  /// No description provided for @accountExportDownload.
  ///
  /// In it, this message translates to:
  /// **'Scarica'**
  String get accountExportDownload;

  /// No description provided for @accountDeleteButton.
  ///
  /// In it, this message translates to:
  /// **'Elimina l’account'**
  String get accountDeleteButton;

  /// No description provided for @accountDeleteTitle.
  ///
  /// In it, this message translates to:
  /// **'Eliminare l’account?'**
  String get accountDeleteTitle;

  /// No description provided for @accountDeleteTitleOf.
  ///
  /// In it, this message translates to:
  /// **'Eliminare l’account di {name}?'**
  String accountDeleteTitleOf(String name);

  /// No description provided for @accountDeleteIntroSelf.
  ///
  /// In it, this message translates to:
  /// **'L’eliminazione non si può annullare. Se ti servono, prima esporta i tuoi dati.'**
  String get accountDeleteIntroSelf;

  /// No description provided for @accountDeleteIntroAdmin.
  ///
  /// In it, this message translates to:
  /// **'Account {email}. L’eliminazione non si può annullare: se servono, {name} può prima esportare i suoi dati dalla pagina Account.'**
  String accountDeleteIntroAdmin(String name, String email);

  /// No description provided for @accountDeleteTripsDeleted.
  ///
  /// In it, this message translates to:
  /// **'Viaggi eliminati (non ci sono altri partecipanti)'**
  String get accountDeleteTripsDeleted;

  /// No description provided for @accountDeleteTripsHandOver.
  ///
  /// In it, this message translates to:
  /// **'Viaggi che passano a un altro proprietario'**
  String get accountDeleteTripsHandOver;

  /// No description provided for @accountDeleteNewOwner.
  ///
  /// In it, this message translates to:
  /// **'a {name}'**
  String accountDeleteNewOwner(String name);

  /// No description provided for @accountDeleteTripsLeft.
  ///
  /// In it, this message translates to:
  /// **'Viaggi condivisi da lasciare'**
  String get accountDeleteTripsLeft;

  /// No description provided for @accountDeleteSharedData.
  ///
  /// In it, this message translates to:
  /// **'Nei viaggi condivisi spese, documenti, liste e proposte restano al gruppo, con il nome “Account eliminato”. Diario e voti alle tappe si eliminano.'**
  String get accountDeleteSharedData;

  /// No description provided for @accountDeleteBalances.
  ///
  /// In it, this message translates to:
  /// **'Saldi ancora aperti: meglio chiuderli prima, dopo potranno segnarli come pagati solo gli altri'**
  String get accountDeleteBalances;

  /// No description provided for @accountDeletePhotos.
  ///
  /// In it, this message translates to:
  /// **'Elimina anche {count, plural, =1{la foto caricata} other{le {count} foto caricate}} nei viaggi condivisi'**
  String accountDeletePhotos(int count);

  /// No description provided for @accountDeletePhotosKept.
  ///
  /// In it, this message translates to:
  /// **'Se non le elimini restano nell’album del viaggio, senza il nome di chi le ha caricate.'**
  String get accountDeletePhotosKept;

  /// No description provided for @accountDeletePhotosTrash.
  ///
  /// In it, this message translates to:
  /// **'Vanno nel cestino di Immich, che si svuota da solo dopo qualche giorno.'**
  String get accountDeletePhotosTrash;

  /// No description provided for @accountDeleteAlsoTitle.
  ///
  /// In it, this message translates to:
  /// **'Si eliminano anche'**
  String get accountDeleteAlsoTitle;

  /// No description provided for @accountDeleteAlso.
  ///
  /// In it, this message translates to:
  /// **'{places, plural, =0{Liste modello} =1{Il luogo salvato, le liste modello} other{I {places} luoghi salvati, le liste modello}}, le notifiche e le sessioni aperte su tutti i dispositivi.'**
  String accountDeleteAlso(int places);

  /// No description provided for @accountDeleteLldapSelf.
  ///
  /// In it, this message translates to:
  /// **'L’utente di Authelia non si elimina: entrando di nuovo troveresti un account vuoto. Per togliere anche l’accesso chiedi all’amministratore.'**
  String get accountDeleteLldapSelf;

  /// No description provided for @accountDeleteLldapAdmin.
  ///
  /// In it, this message translates to:
  /// **'L’utente in lldap resta: per togliere anche l’accesso toglilo dal gruppo {group} (Gestisci utenti), altrimenti entrando di nuovo troverà un account vuoto.'**
  String accountDeleteLldapAdmin(String group);

  /// No description provided for @accountDeleteLldapBlocked.
  ///
  /// In it, this message translates to:
  /// **'L’account è bloccato e resta bloccato: con lo stesso utente di Authelia non si potrà più entrare, nemmeno con un account nuovo. Per riammettere la persona serve un nuovo utente in lldap.'**
  String get accountDeleteLldapBlocked;

  /// No description provided for @accountDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Per confermare scrivi “{name}”'**
  String accountDeleteConfirm(String name);

  /// No description provided for @accountDeleteOffline.
  ///
  /// In it, this message translates to:
  /// **'Per eliminare l’account serve la connessione.'**
  String get accountDeleteOffline;

  /// No description provided for @accountDeleted.
  ///
  /// In it, this message translates to:
  /// **'Account di {name} eliminato.'**
  String accountDeleted(String name);

  /// No description provided for @accountDeletedName.
  ///
  /// In it, this message translates to:
  /// **'Account eliminato'**
  String get accountDeletedName;

  /// No description provided for @debtRemindersTitle.
  ///
  /// In it, this message translates to:
  /// **'Promemoria dei conti'**
  String get debtRemindersTitle;

  /// No description provided for @debtRemindersHint.
  ///
  /// In it, this message translates to:
  /// **'Finché i tuoi conti non tornano'**
  String get debtRemindersHint;

  /// No description provided for @debtRemindersOff.
  ///
  /// In it, this message translates to:
  /// **'Mai'**
  String get debtRemindersOff;

  /// No description provided for @debtRemindersEvery.
  ///
  /// In it, this message translates to:
  /// **'Ogni {days} giorni'**
  String debtRemindersEvery(int days);

  /// No description provided for @offlineEditDebtReminders.
  ///
  /// In it, this message translates to:
  /// **'Promemoria dei conti'**
  String get offlineEditDebtReminders;

  /// No description provided for @notifDebtYouOwe.
  ///
  /// In it, this message translates to:
  /// **'Conti ancora aperti: {count, plural, =1{devi {amount} a {name}} other{devi {amount} a {count} persone}}'**
  String notifDebtYouOwe(String name, String amount, int count);

  /// No description provided for @notifDebtOwedToYou.
  ///
  /// In it, this message translates to:
  /// **'Conti ancora aperti: {count, plural, =1{{name} ti deve {amount}} other{{count} persone ti devono {amount}}}'**
  String notifDebtOwedToYou(String name, String amount, int count);

  /// No description provided for @legKindFlight.
  ///
  /// In it, this message translates to:
  /// **'Volo'**
  String get legKindFlight;

  /// No description provided for @legKindTrain.
  ///
  /// In it, this message translates to:
  /// **'Treno'**
  String get legKindTrain;

  /// No description provided for @legKindBus.
  ///
  /// In it, this message translates to:
  /// **'Bus'**
  String get legKindBus;

  /// No description provided for @legKindFerry.
  ///
  /// In it, this message translates to:
  /// **'Traghetto'**
  String get legKindFerry;

  /// No description provided for @legKindWalk.
  ///
  /// In it, this message translates to:
  /// **'A piedi'**
  String get legKindWalk;

  /// No description provided for @legKindCar.
  ///
  /// In it, this message translates to:
  /// **'Auto'**
  String get legKindCar;

  /// No description provided for @legKindTaxi.
  ///
  /// In it, this message translates to:
  /// **'Taxi'**
  String get legKindTaxi;

  /// No description provided for @legKindTransit.
  ///
  /// In it, this message translates to:
  /// **'Mezzi pubblici'**
  String get legKindTransit;

  /// No description provided for @legKindBike.
  ///
  /// In it, this message translates to:
  /// **'Bici'**
  String get legKindBike;

  /// No description provided for @legKindLift.
  ///
  /// In it, this message translates to:
  /// **'Ci accompagnano'**
  String get legKindLift;

  /// No description provided for @legKindParkingDrop.
  ///
  /// In it, this message translates to:
  /// **'Lascia l’auto al parcheggio'**
  String get legKindParkingDrop;

  /// No description provided for @legKindParkingPickup.
  ///
  /// In it, this message translates to:
  /// **'Riprendi l’auto'**
  String get legKindParkingPickup;

  /// No description provided for @legKindRentalPickup.
  ///
  /// In it, this message translates to:
  /// **'Ritiro auto a noleggio'**
  String get legKindRentalPickup;

  /// No description provided for @legKindRentalReturn.
  ///
  /// In it, this message translates to:
  /// **'Riconsegna auto a noleggio'**
  String get legKindRentalReturn;

  /// No description provided for @legKindSecurity.
  ///
  /// In it, this message translates to:
  /// **'Controlli di sicurezza'**
  String get legKindSecurity;

  /// No description provided for @legKindBaggageClaim.
  ///
  /// In it, this message translates to:
  /// **'Ritiro bagagli'**
  String get legKindBaggageClaim;

  /// No description provided for @legKindOther.
  ///
  /// In it, this message translates to:
  /// **'Altra sosta'**
  String get legKindOther;

  /// No description provided for @legFamilyTicketed.
  ///
  /// In it, this message translates to:
  /// **'Biglietto'**
  String get legFamilyTicketed;

  /// No description provided for @legFamilyFree.
  ///
  /// In it, this message translates to:
  /// **'Libera'**
  String get legFamilyFree;

  /// No description provided for @legFamilyStop.
  ///
  /// In it, this message translates to:
  /// **'Sosta'**
  String get legFamilyStop;

  /// No description provided for @journeyHome.
  ///
  /// In it, this message translates to:
  /// **'Casa'**
  String get journeyHome;

  /// No description provided for @journeyHomeMine.
  ///
  /// In it, this message translates to:
  /// **'La tua casa'**
  String get journeyHomeMine;

  /// No description provided for @journeyHomeOf.
  ///
  /// In it, this message translates to:
  /// **'Casa di {name}'**
  String journeyHomeOf(String name);

  /// No description provided for @journeyUntitled.
  ///
  /// In it, this message translates to:
  /// **'Spostamento'**
  String get journeyUntitled;

  /// No description provided for @journeyYou.
  ///
  /// In it, this message translates to:
  /// **'Tu'**
  String get journeyYou;

  /// No description provided for @journeyFromHome.
  ///
  /// In it, this message translates to:
  /// **'{name} parte da casa alle {time}'**
  String journeyFromHome(String name, String time);

  /// No description provided for @journeyYouFromHome.
  ///
  /// In it, this message translates to:
  /// **'Parti da casa alle {time}'**
  String journeyYouFromHome(String time);

  /// No description provided for @journeyLeaveAt.
  ///
  /// In it, this message translates to:
  /// **'Uscire alle {time}'**
  String journeyLeaveAt(String time);

  /// No description provided for @journeyMeeting.
  ///
  /// In it, this message translates to:
  /// **'Ritrovo alle {time}'**
  String journeyMeeting(String time);

  /// No description provided for @journeyMeetingHere.
  ///
  /// In it, this message translates to:
  /// **'Ritrovo qui'**
  String get journeyMeetingHere;

  /// No description provided for @journeyMeetingTitle.
  ///
  /// In it, this message translates to:
  /// **'Ritrovo'**
  String get journeyMeetingTitle;

  /// No description provided for @journeyMeetingHint.
  ///
  /// In it, this message translates to:
  /// **'Prima del ritrovo ognuno ha le sue tratte; il ritrovo è la prima tratta di tutti.'**
  String get journeyMeetingHint;

  /// No description provided for @journeyMeetingTime.
  ///
  /// In it, this message translates to:
  /// **'Ora del ritrovo'**
  String get journeyMeetingTime;

  /// No description provided for @journeyMeetingAuto.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = calcolata ({time})'**
  String journeyMeetingAuto(String time);

  /// No description provided for @journeyMeetingNote.
  ///
  /// In it, this message translates to:
  /// **'Indicazioni per il ritrovo'**
  String get journeyMeetingNote;

  /// No description provided for @journeyStepsShow.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{Mostra il passo} other{Mostra i {count} passi}}'**
  String journeyStepsShow(int count);

  /// No description provided for @journeyStepsHide.
  ///
  /// In it, this message translates to:
  /// **'Nascondi i passi'**
  String get journeyStepsHide;

  /// No description provided for @journeyBlockMenu.
  ///
  /// In it, this message translates to:
  /// **'Azioni dello spostamento'**
  String get journeyBlockMenu;

  /// No description provided for @journeyEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica lo spostamento'**
  String get journeyEdit;

  /// No description provided for @journeyDefaultPosition.
  ///
  /// In it, this message translates to:
  /// **'Rimetti al posto predefinito'**
  String get journeyDefaultPosition;

  /// No description provided for @journeyLegCount.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =0{Nessuna tratta} =1{1 tratta} other{{count} tratte}}'**
  String journeyLegCount(int count);

  /// No description provided for @journeyHasWarnings.
  ///
  /// In it, this message translates to:
  /// **'Orari da controllare'**
  String get journeyHasWarnings;

  /// No description provided for @journeyTitleField.
  ///
  /// In it, this message translates to:
  /// **'Titolo (facoltativo)'**
  String get journeyTitleField;

  /// No description provided for @journeyDateField.
  ///
  /// In it, this message translates to:
  /// **'Giorno'**
  String get journeyDateField;

  /// No description provided for @journeyDateHint.
  ///
  /// In it, this message translates to:
  /// **'Serve senza biglietti né un’ora di partenza fissa: si parte quando finiscono le tappe prima.'**
  String get journeyDateHint;

  /// No description provided for @journeyLegsTitle.
  ///
  /// In it, this message translates to:
  /// **'Tratte'**
  String get journeyLegsTitle;

  /// No description provided for @journeyLegsNone.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi la prima tratta: un volo, un treno, un taxi, l’auto fino al parcheggio…'**
  String get journeyLegsNone;

  /// No description provided for @journeyAddFirstLeg.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi la prima tratta'**
  String get journeyAddFirstLeg;

  /// No description provided for @journeyAddLeg.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi tratta'**
  String get journeyAddLeg;

  /// No description provided for @journeyAddBefore.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi prima'**
  String get journeyAddBefore;

  /// No description provided for @journeyAddAfter.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi dopo'**
  String get journeyAddAfter;

  /// No description provided for @journeyLegMenu.
  ///
  /// In it, this message translates to:
  /// **'Azioni della tratta'**
  String get journeyLegMenu;

  /// No description provided for @journeyLegNew.
  ///
  /// In it, this message translates to:
  /// **'Nuova tratta'**
  String get journeyLegNew;

  /// No description provided for @journeyLegEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica tratta'**
  String get journeyLegEdit;

  /// No description provided for @journeyLegDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina tratta'**
  String get journeyLegDelete;

  /// No description provided for @journeyDelete.
  ///
  /// In it, this message translates to:
  /// **'Elimina spostamento'**
  String get journeyDelete;

  /// No description provided for @journeyDeleteConfirm.
  ///
  /// In it, this message translates to:
  /// **'Eliminare “{name}” con tutte le sue tratte? I documenti collegati restano, senza collegamento.'**
  String journeyDeleteConfirm(String name);

  /// No description provided for @journeyDefaults.
  ///
  /// In it, this message translates to:
  /// **'Anticipi'**
  String get journeyDefaults;

  /// No description provided for @journeyDefaultsTitle.
  ///
  /// In it, this message translates to:
  /// **'Anticipi degli spostamenti'**
  String get journeyDefaultsTitle;

  /// No description provided for @journeyDefaultsIntro.
  ///
  /// In it, this message translates to:
  /// **'Valgono per tutte le tratte del viaggio che non ne hanno di propri. Un volo oltre 3500 km è intercontinentale.'**
  String get journeyDefaultsIntro;

  /// No description provided for @journeyDefaultsReset.
  ///
  /// In it, this message translates to:
  /// **'Valori predefiniti'**
  String get journeyDefaultsReset;

  /// No description provided for @defaultsFlightAdvance.
  ///
  /// In it, this message translates to:
  /// **'In aeroporto prima di un volo'**
  String get defaultsFlightAdvance;

  /// No description provided for @defaultsLongHaulAdvance.
  ///
  /// In it, this message translates to:
  /// **'Prima di un volo intercontinentale'**
  String get defaultsLongHaulAdvance;

  /// No description provided for @defaultsTrainAdvance.
  ///
  /// In it, this message translates to:
  /// **'In stazione prima di un treno o un bus'**
  String get defaultsTrainAdvance;

  /// No description provided for @defaultsFerryAdvance.
  ///
  /// In it, this message translates to:
  /// **'Al porto prima di un traghetto'**
  String get defaultsFerryAdvance;

  /// No description provided for @defaultsFlightExit.
  ///
  /// In it, this message translates to:
  /// **'Per uscire dall’aeroporto'**
  String get defaultsFlightExit;

  /// No description provided for @defaultsBaggageExit.
  ///
  /// In it, this message translates to:
  /// **'In più con il bagaglio da stiva'**
  String get defaultsBaggageExit;

  /// No description provided for @defaultsFerryExit.
  ///
  /// In it, this message translates to:
  /// **'Per sbarcare dal traghetto'**
  String get defaultsFerryExit;

  /// No description provided for @defaultsShuttle.
  ///
  /// In it, this message translates to:
  /// **'Navetta del parcheggio'**
  String get defaultsShuttle;

  /// No description provided for @defaultsFlightConnection.
  ///
  /// In it, this message translates to:
  /// **'Coincidenza minima tra voli'**
  String get defaultsFlightConnection;

  /// No description provided for @defaultsTrainConnection.
  ///
  /// In it, this message translates to:
  /// **'Coincidenza minima tra treni'**
  String get defaultsTrainConnection;

  /// No description provided for @minutesShort.
  ///
  /// In it, this message translates to:
  /// **'min'**
  String get minutesShort;

  /// No description provided for @legStopPlace.
  ///
  /// In it, this message translates to:
  /// **'Dove'**
  String get legStopPlace;

  /// No description provided for @legPlaceRequired.
  ///
  /// In it, this message translates to:
  /// **'Scegli il luogo della sosta.'**
  String get legPlaceRequired;

  /// No description provided for @legTimesRequired.
  ///
  /// In it, this message translates to:
  /// **'Indica l’ora di partenza e di arrivo del biglietto.'**
  String get legTimesRequired;

  /// No description provided for @legTerminal.
  ///
  /// In it, this message translates to:
  /// **'Terminal'**
  String get legTerminal;

  /// No description provided for @legTerminalValue.
  ///
  /// In it, this message translates to:
  /// **'Terminal {terminal}'**
  String legTerminalValue(String terminal);

  /// No description provided for @legCheckedBaggage.
  ///
  /// In it, this message translates to:
  /// **'Bagaglio da stiva'**
  String get legCheckedBaggage;

  /// No description provided for @legMargins.
  ///
  /// In it, this message translates to:
  /// **'Anticipi di questa tratta'**
  String get legMargins;

  /// No description provided for @legMarginsHint.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = quelli del viaggio: {advance} min prima, {exit} min per uscire'**
  String legMarginsHint(int advance, int exit);

  /// No description provided for @legMarginsHintNew.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = quelli del viaggio'**
  String get legMarginsHintNew;

  /// No description provided for @legAdvance.
  ///
  /// In it, this message translates to:
  /// **'Anticipo'**
  String get legAdvance;

  /// No description provided for @legExit.
  ///
  /// In it, this message translates to:
  /// **'Per uscire'**
  String get legExit;

  /// No description provided for @legMinConnection.
  ///
  /// In it, this message translates to:
  /// **'Coincidenza minima'**
  String get legMinConnection;

  /// No description provided for @legDelay.
  ///
  /// In it, this message translates to:
  /// **'Ritardo'**
  String get legDelay;

  /// No description provided for @legDelayHint.
  ///
  /// In it, this message translates to:
  /// **'Annunciato: sposta partenza e arrivo'**
  String get legDelayHint;

  /// No description provided for @legDurationManual.
  ///
  /// In it, this message translates to:
  /// **'Durata'**
  String get legDurationManual;

  /// No description provided for @legDurationManualHint.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = calcolata dal percorso'**
  String get legDurationManualHint;

  /// No description provided for @legDurationStop.
  ///
  /// In it, this message translates to:
  /// **'Durata'**
  String get legDurationStop;

  /// No description provided for @legDurationStopHint.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = la durata tipica della sosta'**
  String get legDurationStopHint;

  /// No description provided for @legFixedDeparture.
  ///
  /// In it, this message translates to:
  /// **'Partenza a un’ora fissa'**
  String get legFixedDeparture;

  /// No description provided for @legFixedDepartureHint.
  ///
  /// In it, this message translates to:
  /// **'Senza, si parte il più tardi possibile prima di un biglietto o appena possibile dopo.'**
  String get legFixedDepartureHint;

  /// No description provided for @legDriver.
  ///
  /// In it, this message translates to:
  /// **'Chi guida'**
  String get legDriver;

  /// No description provided for @legDriverNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuno indicato'**
  String get legDriverNone;

  /// No description provided for @legDriverValue.
  ///
  /// In it, this message translates to:
  /// **'guida {name}'**
  String legDriverValue(String name);

  /// No description provided for @legDriverYou.
  ///
  /// In it, this message translates to:
  /// **'guidi tu'**
  String get legDriverYou;

  /// No description provided for @legShuttle.
  ///
  /// In it, this message translates to:
  /// **'Con navetta'**
  String get legShuttle;

  /// No description provided for @legShuttleMinutes.
  ///
  /// In it, this message translates to:
  /// **'Navetta'**
  String get legShuttleMinutes;

  /// No description provided for @legShuttleMinutesHint.
  ///
  /// In it, this message translates to:
  /// **'Vuoto = {minutes} min (anticipi del viaggio)'**
  String legShuttleMinutesHint(int minutes);

  /// No description provided for @legOperator.
  ///
  /// In it, this message translates to:
  /// **'Gestore'**
  String get legOperator;

  /// No description provided for @legPassengersHint.
  ///
  /// In it, this message translates to:
  /// **'Nessuno selezionato = tutti. Prima del ritrovo ognuno può avere le sue tratte.'**
  String get legPassengersHint;

  /// No description provided for @legTooFarWalk.
  ///
  /// In it, this message translates to:
  /// **'Troppo lontano a piedi: cambia mezzo o aggiungi uno spostamento'**
  String get legTooFarWalk;

  /// No description provided for @legTooFarBike.
  ///
  /// In it, this message translates to:
  /// **'Troppo lontano in bici: cambia mezzo o aggiungi uno spostamento'**
  String get legTooFarBike;

  /// No description provided for @dayTooFar.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{1 tratta troppo lunga per il mezzo} other{{count} tratte troppo lunghe per il mezzo}}'**
  String dayTooFar(int count);

  /// No description provided for @legEstimated.
  ///
  /// In it, this message translates to:
  /// **'durata stimata'**
  String get legEstimated;

  /// No description provided for @legLate.
  ///
  /// In it, this message translates to:
  /// **'Si arriva {duration} dopo l’ora consigliata'**
  String legLate(String duration);

  /// No description provided for @legShortConnection.
  ///
  /// In it, this message translates to:
  /// **'Coincidenza di soli {duration}'**
  String legShortConnection(String duration);

  /// No description provided for @homeLabel.
  ///
  /// In it, this message translates to:
  /// **'Casa'**
  String get homeLabel;

  /// No description provided for @homeNone.
  ///
  /// In it, this message translates to:
  /// **'Non impostata'**
  String get homeNone;

  /// No description provided for @homeSet.
  ///
  /// In it, this message translates to:
  /// **'Imposta'**
  String get homeSet;

  /// No description provided for @homeChange.
  ///
  /// In it, this message translates to:
  /// **'Cambia'**
  String get homeChange;

  /// No description provided for @homeClear.
  ///
  /// In it, this message translates to:
  /// **'Togli'**
  String get homeClear;

  /// No description provided for @homeHint.
  ///
  /// In it, this message translates to:
  /// **'Da dove parti per il primo spostamento di un viaggio. Solo tu vedi dove: agli altri si mostra «parte da casa».'**
  String get homeHint;

  /// No description provided for @homePick.
  ///
  /// In it, this message translates to:
  /// **'Dove abiti?'**
  String get homePick;

  /// No description provided for @homePickHint.
  ///
  /// In it, this message translates to:
  /// **'Indirizzo o luogo vicino: lo vedi solo tu.'**
  String get homePickHint;

  /// No description provided for @reminderJourneyTitle.
  ///
  /// In it, this message translates to:
  /// **'Tra {minutes} min si parte: {name}'**
  String reminderJourneyTitle(int minutes, String name);

  /// No description provided for @reminderJourneyBody.
  ///
  /// In it, this message translates to:
  /// **'Uscire alle {time} da {place} ({leg})'**
  String reminderJourneyBody(String time, String place, String leg);

  /// No description provided for @reminderJourneyBodyShort.
  ///
  /// In it, this message translates to:
  /// **'Uscire alle {time}'**
  String reminderJourneyBodyShort(String time);

  /// No description provided for @offlineEditJourney.
  ///
  /// In it, this message translates to:
  /// **'Spostamento “{name}” modificato'**
  String offlineEditJourney(String name);

  /// No description provided for @notifJourneyOnTimeAny.
  ///
  /// In it, this message translates to:
  /// **'Di nuovo in orario'**
  String get notifJourneyOnTimeAny;

  /// No description provided for @notifJourneyOnTime.
  ///
  /// In it, this message translates to:
  /// **'{leg} di nuovo in orario'**
  String notifJourneyOnTime(String leg);

  /// No description provided for @notifJourneyLateAny.
  ///
  /// In it, this message translates to:
  /// **'Ritardo di {duration}'**
  String notifJourneyLateAny(String duration);

  /// No description provided for @notifJourneyLate.
  ///
  /// In it, this message translates to:
  /// **'{leg} in ritardo di {duration}'**
  String notifJourneyLate(String leg, String duration);

  /// No description provided for @notifJourneyEarlyAny.
  ///
  /// In it, this message translates to:
  /// **'In anticipo di {duration}'**
  String notifJourneyEarlyAny(String duration);

  /// No description provided for @notifJourneyEarly.
  ///
  /// In it, this message translates to:
  /// **'{leg} in anticipo di {duration}'**
  String notifJourneyEarly(String leg, String duration);

  /// No description provided for @notifJourneyArrival.
  ///
  /// In it, this message translates to:
  /// **'{what}: arrivo alle {time}'**
  String notifJourneyArrival(String what, String time);

  /// No description provided for @notifJourneyArrivalAt.
  ///
  /// In it, this message translates to:
  /// **'{what}: arrivo a {place} alle {time}'**
  String notifJourneyArrivalAt(String what, String place, String time);

  /// No description provided for @parkedLevel.
  ///
  /// In it, this message translates to:
  /// **'Piano {level}'**
  String parkedLevel(String level);

  /// No description provided for @parkedSpot.
  ///
  /// In it, this message translates to:
  /// **'Posto {spot}'**
  String parkedSpot(String spot);

  /// No description provided for @parkedTicket.
  ///
  /// In it, this message translates to:
  /// **'Ticket {ticket}'**
  String parkedTicket(String ticket);

  /// No description provided for @parkedCarAt.
  ///
  /// In it, this message translates to:
  /// **'Auto lasciata a {place}'**
  String parkedCarAt(String place);

  /// No description provided for @rentalPickedUpAt.
  ///
  /// In it, this message translates to:
  /// **'Auto ritirata a {place}'**
  String rentalPickedUpAt(String place);

  /// No description provided for @parkedCarValue.
  ///
  /// In it, this message translates to:
  /// **'Auto: {where}'**
  String parkedCarValue(String where);

  /// No description provided for @parkedCarUnknown.
  ///
  /// In it, this message translates to:
  /// **'Non è stato segnato dove è rimasta l’auto.'**
  String get parkedCarUnknown;

  /// No description provided for @parkedCarAddPhoto.
  ///
  /// In it, this message translates to:
  /// **'Foto dell’auto'**
  String get parkedCarAddPhoto;

  /// No description provided for @parkedCarPhotoQueued.
  ///
  /// In it, this message translates to:
  /// **'Foto aggiunta: parte appena c’è rete.'**
  String get parkedCarPhotoQueued;

  /// No description provided for @parkedCarTitle.
  ///
  /// In it, this message translates to:
  /// **'Dove ho lasciato l’auto'**
  String get parkedCarTitle;

  /// No description provided for @parkedCarHint.
  ///
  /// In it, this message translates to:
  /// **'Da segnare quando la lasci: al ritorno lo ritrovi nella sosta per riprenderla.'**
  String get parkedCarHint;

  /// No description provided for @parkedLevelField.
  ///
  /// In it, this message translates to:
  /// **'Piano'**
  String get parkedLevelField;

  /// No description provided for @parkedSpotField.
  ///
  /// In it, this message translates to:
  /// **'Fila o posto'**
  String get parkedSpotField;

  /// No description provided for @parkedTicketField.
  ///
  /// In it, this message translates to:
  /// **'Numero del ticket'**
  String get parkedTicketField;

  /// No description provided for @parkedNoteField.
  ///
  /// In it, this message translates to:
  /// **'Indicazioni'**
  String get parkedNoteField;

  /// No description provided for @parkedNoteHint.
  ///
  /// In it, this message translates to:
  /// **'Es. vicino all’ascensore blu'**
  String get parkedNoteHint;

  /// No description provided for @parkedCarPhotoLater.
  ///
  /// In it, this message translates to:
  /// **'Salvata la sosta, potrai aggiungere le foto dell’auto.'**
  String get parkedCarPhotoLater;

  /// No description provided for @legRate.
  ///
  /// In it, this message translates to:
  /// **'Tariffa'**
  String get legRate;

  /// No description provided for @legRateHint.
  ///
  /// In it, this message translates to:
  /// **'Come testo, es. 12 € al giorno'**
  String get legRateHint;

  /// No description provided for @legRateValue.
  ///
  /// In it, this message translates to:
  /// **'Tariffa {rate}'**
  String legRateValue(String rate);

  /// No description provided for @legOpeningHours.
  ///
  /// In it, this message translates to:
  /// **'Orari'**
  String get legOpeningHours;

  /// No description provided for @legOpeningHoursHint.
  ///
  /// In it, this message translates to:
  /// **'Es. 6–24, chiavi alla cassa'**
  String get legOpeningHoursHint;

  /// No description provided for @legOpeningHoursValue.
  ///
  /// In it, this message translates to:
  /// **'Orari: {hours}'**
  String legOpeningHoursValue(String hours);

  /// No description provided for @legPairedParking.
  ///
  /// In it, this message translates to:
  /// **'Dove l’hai lasciata'**
  String get legPairedParking;

  /// No description provided for @legPairedRental.
  ///
  /// In it, this message translates to:
  /// **'Dove l’hai ritirata'**
  String get legPairedRental;

  /// No description provided for @legPairedNone.
  ///
  /// In it, this message translates to:
  /// **'Nessuna'**
  String get legPairedNone;

  /// No description provided for @legPairedNoneParking.
  ///
  /// In it, this message translates to:
  /// **'Nel viaggio non c’è ancora una sosta in cui si lascia l’auto.'**
  String get legPairedNoneParking;

  /// No description provided for @legPairedNoneRental.
  ///
  /// In it, this message translates to:
  /// **'Nel viaggio non c’è ancora il ritiro di un’auto a noleggio.'**
  String get legPairedNoneRental;

  /// No description provided for @legNeedsTimes.
  ///
  /// In it, this message translates to:
  /// **'Orari da completare'**
  String get legNeedsTimes;

  /// No description provided for @legNeedsTimesHint.
  ///
  /// In it, this message translates to:
  /// **'Biglietto da completare: indica giorno e ora di partenza e di arrivo.'**
  String get legNeedsTimesHint;

  /// No description provided for @legDelayed.
  ///
  /// In it, this message translates to:
  /// **'In ritardo di {duration}'**
  String legDelayed(String duration);

  /// No description provided for @legEarly.
  ///
  /// In it, this message translates to:
  /// **'In anticipo di {duration}'**
  String legEarly(String duration);

  /// No description provided for @legDelayTitle.
  ///
  /// In it, this message translates to:
  /// **'Ritardo: {leg}'**
  String legDelayTitle(String leg);

  /// No description provided for @legDelayIntro.
  ///
  /// In it, this message translates to:
  /// **'Il resto dello spostamento si sposta e chi fa la tratta riceve un avviso con l’ora d’arrivo.'**
  String get legDelayIntro;

  /// No description provided for @legDelayOnTime.
  ///
  /// In it, this message translates to:
  /// **'In orario'**
  String get legDelayOnTime;

  /// No description provided for @legDelayAction.
  ///
  /// In it, this message translates to:
  /// **'Indica un ritardo'**
  String get legDelayAction;

  /// No description provided for @legDelaySaved.
  ///
  /// In it, this message translates to:
  /// **'Ritardo indicato: chi fa la tratta riceve un avviso.'**
  String get legDelaySaved;

  /// No description provided for @legAddExpense.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi come spesa'**
  String get legAddExpense;

  /// No description provided for @legExpenseValue.
  ///
  /// In it, this message translates to:
  /// **'Spesa segnata: {amount}'**
  String legExpenseValue(String amount);

  /// No description provided for @expenseFromLeg.
  ///
  /// In it, this message translates to:
  /// **'Dalla tratta: {leg}'**
  String expenseFromLeg(String leg);

  /// No description provided for @journeyReverse.
  ///
  /// In it, this message translates to:
  /// **'Crea il ritorno'**
  String get journeyReverse;

  /// No description provided for @journeyReverseIntro.
  ///
  /// In it, this message translates to:
  /// **'Le tratte si rovesciano: i biglietti restano da completare con orari, numero e prenotazione.'**
  String get journeyReverseIntro;

  /// No description provided for @journeyReverseIntroTicket.
  ///
  /// In it, this message translates to:
  /// **'Le tratte si rovesciano. Del biglietto puoi scrivere già orari e numero; prenotazione e posti si completano dopo.'**
  String get journeyReverseIntroTicket;

  /// No description provided for @journeyReverseCreatedTimed.
  ///
  /// In it, this message translates to:
  /// **'Ritorno creato con gli orari del biglietto.'**
  String get journeyReverseCreatedTimed;

  /// No description provided for @journeyReverseCreate.
  ///
  /// In it, this message translates to:
  /// **'Crea'**
  String get journeyReverseCreate;

  /// No description provided for @journeyReverseCreated.
  ///
  /// In it, this message translates to:
  /// **'Ritorno creato: completa i biglietti con orari e numero.'**
  String get journeyReverseCreated;

  /// No description provided for @journeyQuickStart.
  ///
  /// In it, this message translates to:
  /// **'Come ci vai?'**
  String get journeyQuickStart;

  /// No description provided for @journeyQuickStartHint.
  ///
  /// In it, this message translates to:
  /// **'Un modello o tre domande preparano le tratte; poi completi orari e dettagli.'**
  String get journeyQuickStartHint;

  /// No description provided for @journeyWizardOpen.
  ///
  /// In it, this message translates to:
  /// **'Rispondi a tre domande'**
  String get journeyWizardOpen;

  /// No description provided for @journeyLegsOneByOne.
  ///
  /// In it, this message translates to:
  /// **'Oppure aggiungi le tratte una per una.'**
  String get journeyLegsOneByOne;

  /// No description provided for @templateCarParkingFlight.
  ///
  /// In it, this message translates to:
  /// **'Auto + parcheggio + volo'**
  String get templateCarParkingFlight;

  /// No description provided for @templateTrainFlight.
  ///
  /// In it, this message translates to:
  /// **'Treno + volo'**
  String get templateTrainFlight;

  /// No description provided for @templateFlightShuttle.
  ///
  /// In it, this message translates to:
  /// **'Volo + navetta'**
  String get templateFlightShuttle;

  /// No description provided for @wizardTitle.
  ///
  /// In it, this message translates to:
  /// **'Nuovo spostamento'**
  String get wizardTitle;

  /// No description provided for @wizardStep.
  ///
  /// In it, this message translates to:
  /// **'Domanda {step} di {total}'**
  String wizardStep(int step, int total);

  /// No description provided for @wizardBack.
  ///
  /// In it, this message translates to:
  /// **'Indietro'**
  String get wizardBack;

  /// No description provided for @wizardNext.
  ///
  /// In it, this message translates to:
  /// **'Avanti'**
  String get wizardNext;

  /// No description provided for @wizardCreate.
  ///
  /// In it, this message translates to:
  /// **'Crea lo spostamento'**
  String get wizardCreate;

  /// No description provided for @wizardMainQuestion.
  ///
  /// In it, this message translates to:
  /// **'Con cosa viaggi?'**
  String get wizardMainQuestion;

  /// No description provided for @wizardTicketTimes.
  ///
  /// In it, this message translates to:
  /// **'Orari del biglietto, se li sai già'**
  String get wizardTicketTimes;

  /// No description provided for @wizardTimesLater.
  ///
  /// In it, this message translates to:
  /// **'Orari locali come sul biglietto. Se non li sai ancora lasciali vuoti: si completano dopo nella tratta, con prenotazione e posti.'**
  String get wizardTimesLater;

  /// No description provided for @wizardApproachQuestion.
  ///
  /// In it, this message translates to:
  /// **'Come arrivi a {place}?'**
  String wizardApproachQuestion(String place);

  /// No description provided for @wizardOnwardQuestion.
  ///
  /// In it, this message translates to:
  /// **'Da {place} come prosegui?'**
  String wizardOnwardQuestion(String place);

  /// No description provided for @wizardOrigin.
  ///
  /// In it, this message translates to:
  /// **'Da dove parti'**
  String get wizardOrigin;

  /// No description provided for @wizardDestination.
  ///
  /// In it, this message translates to:
  /// **'Dove vai'**
  String get wizardDestination;

  /// No description provided for @wizardAirportFrom.
  ///
  /// In it, this message translates to:
  /// **'Aeroporto di partenza'**
  String get wizardAirportFrom;

  /// No description provided for @wizardAirportTo.
  ///
  /// In it, this message translates to:
  /// **'Aeroporto di arrivo'**
  String get wizardAirportTo;

  /// No description provided for @wizardStationFrom.
  ///
  /// In it, this message translates to:
  /// **'Stazione di partenza'**
  String get wizardStationFrom;

  /// No description provided for @wizardStationTo.
  ///
  /// In it, this message translates to:
  /// **'Stazione di arrivo'**
  String get wizardStationTo;

  /// No description provided for @wizardPortFrom.
  ///
  /// In it, this message translates to:
  /// **'Porto di partenza'**
  String get wizardPortFrom;

  /// No description provided for @wizardPortTo.
  ///
  /// In it, this message translates to:
  /// **'Porto di arrivo'**
  String get wizardPortTo;

  /// No description provided for @wizardCarParking.
  ///
  /// In it, this message translates to:
  /// **'Auto e parcheggio'**
  String get wizardCarParking;

  /// No description provided for @wizardAlreadyThere.
  ///
  /// In it, this message translates to:
  /// **'Sono già lì'**
  String get wizardAlreadyThere;

  /// No description provided for @wizardShuttle.
  ///
  /// In it, this message translates to:
  /// **'Navetta'**
  String get wizardShuttle;

  /// No description provided for @wizardRental.
  ///
  /// In it, this message translates to:
  /// **'Auto a noleggio'**
  String get wizardRental;

  /// No description provided for @wizardPickedUp.
  ///
  /// In it, this message translates to:
  /// **'Mi vengono a prendere'**
  String get wizardPickedUp;

  /// No description provided for @wizardNothingAfter.
  ///
  /// In it, this message translates to:
  /// **'Niente'**
  String get wizardNothingAfter;

  /// No description provided for @wizardParkingHint.
  ///
  /// In it, this message translates to:
  /// **'Il parcheggio si mette alla partenza, con la navetta: luogo, tariffa e posto si cambiano nella sosta.'**
  String get wizardParkingHint;

  /// No description provided for @wizardOriginRequired.
  ///
  /// In it, this message translates to:
  /// **'Indica da dove parti.'**
  String get wizardOriginRequired;

  /// No description provided for @wizardDestinationRequired.
  ///
  /// In it, this message translates to:
  /// **'Indica dove vai.'**
  String get wizardDestinationRequired;

  /// No description provided for @offlineStepDone.
  ///
  /// In it, this message translates to:
  /// **'Passo fatto: {step}'**
  String offlineStepDone(String step);

  /// No description provided for @offlineStepUndone.
  ///
  /// In it, this message translates to:
  /// **'Passo da fare: {step}'**
  String offlineStepUndone(String step);

  /// No description provided for @docKindIdCard.
  ///
  /// In it, this message translates to:
  /// **'Carta d’identità'**
  String get docKindIdCard;

  /// No description provided for @docKindPassport.
  ///
  /// In it, this message translates to:
  /// **'Passaporto'**
  String get docKindPassport;

  /// No description provided for @docKindVisa.
  ///
  /// In it, this message translates to:
  /// **'Visto'**
  String get docKindVisa;

  /// No description provided for @docKindTravelAuthorization.
  ///
  /// In it, this message translates to:
  /// **'Autorizzazione al viaggio (ESTA, eTA...)'**
  String get docKindTravelAuthorization;

  /// No description provided for @docKindDrivingLicence.
  ///
  /// In it, this message translates to:
  /// **'Patente'**
  String get docKindDrivingLicence;

  /// No description provided for @docNeedsPassport.
  ///
  /// In it, this message translates to:
  /// **'Per {place} serve il passaporto, valido fino alla fine del viaggio.'**
  String docNeedsPassport(String place);

  /// No description provided for @docExpired.
  ///
  /// In it, this message translates to:
  /// **'{kind} ({country}) ha superato la scadenza del {date}.'**
  String docExpired(String kind, String country, String date);

  /// No description provided for @docExpiresDuring.
  ///
  /// In it, this message translates to:
  /// **'{kind} ({country}) scade il {date}, prima della fine del viaggio.'**
  String docExpiresDuring(String kind, String country, String date);

  /// No description provided for @docsLabel.
  ///
  /// In it, this message translates to:
  /// **'Documenti'**
  String get docsLabel;

  /// No description provided for @docsNone.
  ///
  /// In it, this message translates to:
  /// **'Nessun documento'**
  String get docsNone;

  /// No description provided for @docExpiresOn.
  ///
  /// In it, this message translates to:
  /// **'scade il {date}'**
  String docExpiresOn(String date);

  /// No description provided for @docsHint.
  ///
  /// In it, this message translates to:
  /// **'Tipo, paese e scadenza dei tuoi documenti: li vedi solo tu, per gli avvisi nei viaggi.'**
  String get docsHint;

  /// No description provided for @docsAdd.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi documento'**
  String get docsAdd;

  /// No description provided for @docsEdit.
  ///
  /// In it, this message translates to:
  /// **'Modifica documento'**
  String get docsEdit;

  /// No description provided for @docsKind.
  ///
  /// In it, this message translates to:
  /// **'Tipo'**
  String get docsKind;

  /// No description provided for @docsCountry.
  ///
  /// In it, this message translates to:
  /// **'Paese'**
  String get docsCountry;

  /// No description provided for @docsExpires.
  ///
  /// In it, this message translates to:
  /// **'Scadenza'**
  String get docsExpires;

  /// No description provided for @docsNoNumbers.
  ///
  /// In it, this message translates to:
  /// **'Il numero del documento non serve e non si salva.'**
  String get docsNoNumbers;

  /// No description provided for @legBaggageAllowance.
  ///
  /// In it, this message translates to:
  /// **'Franchigia bagagli'**
  String get legBaggageAllowance;

  /// No description provided for @legBaggageAllowanceHint.
  ///
  /// In it, this message translates to:
  /// **'Es. 1 bagaglio a mano 10 kg + 1 in stiva 23 kg'**
  String get legBaggageAllowanceHint;

  /// No description provided for @legCheckInHours.
  ///
  /// In it, this message translates to:
  /// **'Check-in online da'**
  String get legCheckInHours;

  /// No description provided for @legCheckInHoursHint.
  ///
  /// In it, this message translates to:
  /// **'Ore prima della partenza'**
  String get legCheckInHoursHint;

  /// No description provided for @hoursShort.
  ///
  /// In it, this message translates to:
  /// **'h'**
  String get hoursShort;

  /// No description provided for @legCheckInUrl.
  ///
  /// In it, this message translates to:
  /// **'Link del check-in'**
  String get legCheckInUrl;

  /// No description provided for @todayJourneyDone.
  ///
  /// In it, this message translates to:
  /// **'Tutti i passi fatti'**
  String get todayJourneyDone;

  /// No description provided for @todayStepsDone.
  ///
  /// In it, this message translates to:
  /// **'{done} di {total} passi fatti'**
  String todayStepsDone(int done, int total);

  /// No description provided for @meetingOnTheWay.
  ///
  /// In it, this message translates to:
  /// **'{name}: in arrivo'**
  String meetingOnTheWay(String name);

  /// No description provided for @meetingArrived.
  ///
  /// In it, this message translates to:
  /// **'{name}: al ritrovo dalle {time}'**
  String meetingArrived(String name, String time);

  /// No description provided for @todayStepNavigate.
  ///
  /// In it, this message translates to:
  /// **'Naviga'**
  String get todayStepNavigate;

  /// No description provided for @todayCheckIn.
  ///
  /// In it, this message translates to:
  /// **'Check-in online'**
  String get todayCheckIn;

  /// No description provided for @todayCheckInFailed.
  ///
  /// In it, this message translates to:
  /// **'Non riesco ad aprire il check-in.'**
  String get todayCheckInFailed;

  /// No description provided for @zoneShift.
  ///
  /// In it, this message translates to:
  /// **'Fuso orario: {shift}'**
  String zoneShift(String shift);

  /// No description provided for @jetLagEast.
  ///
  /// In it, this message translates to:
  /// **'jet lag: a letto prima e luce al mattino'**
  String get jetLagEast;

  /// No description provided for @jetLagWest.
  ///
  /// In it, this message translates to:
  /// **'jet lag: luce nel pomeriggio, svegli fino a sera'**
  String get jetLagWest;

  /// No description provided for @reminderShuttleTitle.
  ///
  /// In it, this message translates to:
  /// **'Navetta tra {minutes} min'**
  String reminderShuttleTitle(int minutes);

  /// No description provided for @reminderShuttleBody.
  ///
  /// In it, this message translates to:
  /// **'La navetta per il terminal parte alle {time} da {place}'**
  String reminderShuttleBody(String time, String place);

  /// No description provided for @reminderBoardingTitle.
  ///
  /// In it, this message translates to:
  /// **'Imbarco a breve: {leg}'**
  String reminderBoardingTitle(String leg);

  /// No description provided for @reminderBoardingBody.
  ///
  /// In it, this message translates to:
  /// **'Imbarco verso le {boarding}, partenza alle {departure}'**
  String reminderBoardingBody(String boarding, String departure);

  /// No description provided for @reminderCheckInTitle.
  ///
  /// In it, this message translates to:
  /// **'Check-in online aperto: {leg}'**
  String reminderCheckInTitle(String leg);

  /// No description provided for @reminderCheckInBody.
  ///
  /// In it, this message translates to:
  /// **'Partenza {date} alle {time}'**
  String reminderCheckInBody(String date, String time);

  /// No description provided for @packingAllowances.
  ///
  /// In it, this message translates to:
  /// **'Franchigia bagagli'**
  String get packingAllowances;

  /// No description provided for @packingLiquidsWord.
  ///
  /// In it, this message translates to:
  /// **'liquidi'**
  String get packingLiquidsWord;

  /// No description provided for @packingLiquids.
  ///
  /// In it, this message translates to:
  /// **'Liquidi in busta trasparente (max 100 ml ciascuno)'**
  String get packingLiquids;

  /// No description provided for @packingLiquidsAdd.
  ///
  /// In it, this message translates to:
  /// **'Con un volo: aggiungi i liquidi in busta'**
  String get packingLiquidsAdd;

  /// No description provided for @serverTitle.
  ///
  /// In it, this message translates to:
  /// **'Il tuo server'**
  String get serverTitle;

  /// No description provided for @serverHint.
  ///
  /// In it, this message translates to:
  /// **'Travel Planner funziona con il server del tuo gruppo. Scrivi il suo indirizzo: te lo dà chi lo gestisce.'**
  String get serverHint;

  /// No description provided for @serverLabel.
  ///
  /// In it, this message translates to:
  /// **'Indirizzo del server'**
  String get serverLabel;

  /// No description provided for @serverContinue.
  ///
  /// In it, this message translates to:
  /// **'Continua'**
  String get serverContinue;

  /// No description provided for @serverChange.
  ///
  /// In it, this message translates to:
  /// **'Cambia'**
  String get serverChange;

  /// No description provided for @serverChangeTitle.
  ///
  /// In it, this message translates to:
  /// **'Cambia server'**
  String get serverChangeTitle;

  /// No description provided for @serverChangeHint.
  ///
  /// In it, this message translates to:
  /// **'Uscirai dal tuo account e l’app si riavvierà. Viaggi e mappe salvati sul telefono si cancellano; quelli sul server restano.'**
  String get serverChangeHint;

  /// No description provided for @serverCurrent.
  ///
  /// In it, this message translates to:
  /// **'Server: {server}'**
  String serverCurrent(String server);

  /// No description provided for @accountServer.
  ///
  /// In it, this message translates to:
  /// **'Server'**
  String get accountServer;

  /// No description provided for @serverErrorInvalid.
  ///
  /// In it, this message translates to:
  /// **'Questo non sembra un indirizzo. Scrivilo come viaggi.example.com.'**
  String get serverErrorInvalid;

  /// No description provided for @serverErrorInsecure.
  ///
  /// In it, this message translates to:
  /// **'Serve un indirizzo https://: con http:// accesso e viaggi passerebbero in chiaro su Internet.'**
  String get serverErrorInsecure;

  /// No description provided for @serverErrorUnreachable.
  ///
  /// In it, this message translates to:
  /// **'Il server non risponde. Controlla l’indirizzo e la connessione.'**
  String get serverErrorUnreachable;

  /// No description provided for @serverErrorCertificate.
  ///
  /// In it, this message translates to:
  /// **'Il certificato di questo server non è valido. Avvisa chi lo gestisce.'**
  String get serverErrorCertificate;

  /// No description provided for @serverErrorOther.
  ///
  /// In it, this message translates to:
  /// **'A questo indirizzo non c’è un server Travel Planner.'**
  String get serverErrorOther;

  /// No description provided for @serverErrorSave.
  ///
  /// In it, this message translates to:
  /// **'Non è stato possibile salvare l’indirizzo. Riprova.'**
  String get serverErrorSave;

  /// No description provided for @serverPendingTitle.
  ///
  /// In it, this message translates to:
  /// **'Cambiare server senza inviare le modifiche?'**
  String get serverPendingTitle;

  /// No description provided for @serverPending.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, =1{C’è una modifica fatta offline non ancora inviata: cambiando server andrà persa. Torna online per inviarla.} other{Ci sono {count} modifiche fatte offline non ancora inviate: cambiando server andranno perse. Torna online per inviarle.}}'**
  String serverPending(int count);

  /// No description provided for @serverChangeAnyway.
  ///
  /// In it, this message translates to:
  /// **'Cambia comunque'**
  String get serverChangeAnyway;

  /// No description provided for @serverOldUnreachableTitle.
  ///
  /// In it, this message translates to:
  /// **'Il server attuale non risponde'**
  String get serverOldUnreachableTitle;

  /// No description provided for @serverOldUnreachable.
  ///
  /// In it, this message translates to:
  /// **'Puoi cambiare lo stesso. Il telefono dimentica subito il tuo accesso a {server}; sul server la sessione resta aperta finché non scade da sola.'**
  String serverOldUnreachable(String server);

  /// No description provided for @serverRestart.
  ///
  /// In it, this message translates to:
  /// **'Per completare il cambio di server chiudi l’app e riaprila.'**
  String get serverRestart;

  /// No description provided for @loginSessionExpired.
  ///
  /// In it, this message translates to:
  /// **'La sessione è scaduta: accedi di nuovo per continuare.'**
  String get loginSessionExpired;

  /// No description provided for @loginSessionExpiredWaiting.
  ///
  /// In it, this message translates to:
  /// **'La sessione è scaduta. {count, plural, =1{Una modifica non ancora inviata è conservata su questo dispositivo: partirà} other{{count} modifiche non ancora inviate sono conservate su questo dispositivo: partiranno}} quando rientri con lo stesso account.'**
  String loginSessionExpiredWaiting(int count);

  /// No description provided for @offlineServerOutdated.
  ///
  /// In it, this message translates to:
  /// **'Il server non conosce ancora questa funzione: va aggiornato. La modifica resta in attesa.'**
  String get offlineServerOutdated;

  /// No description provided for @offlineFileMissing.
  ///
  /// In it, this message translates to:
  /// **'Il file non è più sul dispositivo.'**
  String get offlineFileMissing;

  /// No description provided for @offlineStuckShort.
  ///
  /// In it, this message translates to:
  /// **'Invio in attesa'**
  String get offlineStuckShort;

  /// No description provided for @offlineStuck.
  ///
  /// In it, this message translates to:
  /// **'Il server non è riuscito a salvare qualche modifica: l’app riprova da sola.'**
  String get offlineStuck;

  /// No description provided for @offlineQueueTitle.
  ///
  /// In it, this message translates to:
  /// **'Da inviare'**
  String get offlineQueueTitle;

  /// No description provided for @offlineQueueEmpty.
  ///
  /// In it, this message translates to:
  /// **'È stato inviato tutto.'**
  String get offlineQueueEmpty;

  /// No description provided for @offlineDiscard.
  ///
  /// In it, this message translates to:
  /// **'Rinuncia'**
  String get offlineDiscard;

  /// No description provided for @offlineDiscardTitle.
  ///
  /// In it, this message translates to:
  /// **'Rinunciare a questa modifica?'**
  String get offlineDiscardTitle;

  /// No description provided for @offlineDiscardMessage.
  ///
  /// In it, this message translates to:
  /// **'“{name}” non sarà inviata e andrà persa. Le altre restano in coda.'**
  String offlineDiscardMessage(String name);

  /// No description provided for @tripShortenNights.
  ///
  /// In it, this message translates to:
  /// **'le ultime notti di {count, plural, =1{1 pernottamento} other{{count} pernottamenti}}'**
  String tripShortenNights(int count);

  /// No description provided for @legHomeLocked.
  ///
  /// In it, this message translates to:
  /// **'Passa dalla Casa di {name}: partenza, arrivo e mezzo li cambia solo {name}.'**
  String legHomeLocked(String name);

  /// No description provided for @passTitle.
  ///
  /// In it, this message translates to:
  /// **'Carta d’imbarco'**
  String get passTitle;

  /// No description provided for @passImport.
  ///
  /// In it, this message translates to:
  /// **'Da una carta d’imbarco'**
  String get passImport;

  /// No description provided for @passUnreadable.
  ///
  /// In it, this message translates to:
  /// **'Il file non si legge: serve la carta d’imbarco in formato .pkpass, quella che si aggiunge al Wallet.'**
  String get passUnreadable;

  /// No description provided for @passNotBoarding.
  ///
  /// In it, this message translates to:
  /// **'Questo file è un altro tipo di biglietto: qui si leggono solo le carte d’imbarco.'**
  String get passNotBoarding;

  /// No description provided for @passDestination.
  ///
  /// In it, this message translates to:
  /// **'Dove salvarla'**
  String get passDestination;

  /// No description provided for @passNewJourney.
  ///
  /// In it, this message translates to:
  /// **'Nuovo spostamento'**
  String get passNewJourney;

  /// No description provided for @passComplete.
  ///
  /// In it, this message translates to:
  /// **'Completa {ticket}'**
  String passComplete(String ticket);

  /// No description provided for @passAddTo.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi a {journey}'**
  String passAddTo(String journey);

  /// No description provided for @passDepartureUncertain.
  ///
  /// In it, this message translates to:
  /// **'L’ora di partenza potrebbe essere quella dell’imbarco: controllala sul biglietto.'**
  String get passDepartureUncertain;

  /// No description provided for @passArrivalMissing.
  ///
  /// In it, this message translates to:
  /// **'La carta d’imbarco non dice quando si arriva: scrivilo tu. Senza, il biglietto resta da completare e la partenza va nelle note.'**
  String get passArrivalMissing;

  /// No description provided for @passArrivalKept.
  ///
  /// In it, this message translates to:
  /// **'La carta d’imbarco non dice quando si arriva: scrivilo tu, altrimenti nel biglietto restano gli orari che ci sono già.'**
  String get passArrivalKept;

  /// No description provided for @passTimesMissing.
  ///
  /// In it, this message translates to:
  /// **'Gli orari non sono sulla carta d’imbarco: scrivili tu, o lasciali vuoti e completa il biglietto dopo. Sono orari locali.'**
  String get passTimesMissing;

  /// No description provided for @passOutsideTrip.
  ///
  /// In it, this message translates to:
  /// **'Il {date} è fuori dalle date del viaggio.'**
  String passOutsideTrip(String date);

  /// No description provided for @passReplace.
  ///
  /// In it, this message translates to:
  /// **'Sostituisci i dati già scritti'**
  String get passReplace;

  /// No description provided for @passReplaceHint.
  ///
  /// In it, this message translates to:
  /// **'{count, plural, one{Un dato è diverso da quello del biglietto nel viaggio.} other{{count} dati sono diversi da quelli del biglietto nel viaggio.}}'**
  String passReplaceHint(int count);

  /// No description provided for @passAttach.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi il file ai documenti'**
  String get passAttach;

  /// No description provided for @passAttachHint.
  ///
  /// In it, this message translates to:
  /// **'Lo vede tutto il gruppo, con il nome del passeggero e il codice a barre.'**
  String get passAttachHint;

  /// No description provided for @passDepartureNote.
  ///
  /// In it, this message translates to:
  /// **'Partenza letta dalla carta d’imbarco: {date}, {time}'**
  String passDepartureNote(String date, String time);

  /// No description provided for @passDepartureRequired.
  ///
  /// In it, this message translates to:
  /// **'Scrivi anche l’ora di partenza, o togli quella di arrivo.'**
  String get passDepartureRequired;

  /// No description provided for @passSaved.
  ///
  /// In it, this message translates to:
  /// **'Biglietto salvato.'**
  String get passSaved;

  /// No description provided for @passSavedAttached.
  ///
  /// In it, this message translates to:
  /// **'Biglietto salvato. Il file arriva tra i documenti appena c’è rete.'**
  String get passSavedAttached;

  /// No description provided for @incomingTripTitle.
  ///
  /// In it, this message translates to:
  /// **'In quale viaggio?'**
  String get incomingTripTitle;

  /// No description provided for @incomingNoTrips.
  ///
  /// In it, this message translates to:
  /// **'Non ci sono viaggi che puoi modificare: creane uno e condividi di nuovo.'**
  String get incomingNoTrips;

  /// No description provided for @incomingUnsupported.
  ///
  /// In it, this message translates to:
  /// **'Da un’altra app si aggiungono PDF, immagini, testi, carte d’imbarco e link di luoghi.'**
  String get incomingUnsupported;

  /// No description provided for @incomingUnreadable.
  ///
  /// In it, this message translates to:
  /// **'Il file condiviso non si legge: riprova dall’app di partenza.'**
  String get incomingUnreadable;

  /// No description provided for @incomingContinue.
  ///
  /// In it, this message translates to:
  /// **'Continua'**
  String get incomingContinue;

  /// No description provided for @incomingPlaceTitle.
  ///
  /// In it, this message translates to:
  /// **'Salva un luogo'**
  String get incomingPlaceTitle;

  /// No description provided for @incomingPlaceLooking.
  ///
  /// In it, this message translates to:
  /// **'Cerco il luogo del link…'**
  String get incomingPlaceLooking;

  /// No description provided for @incomingPlacePoint.
  ///
  /// In it, this message translates to:
  /// **'Il punto del link'**
  String get incomingPlacePoint;

  /// No description provided for @incomingPlaceName.
  ///
  /// In it, this message translates to:
  /// **'Nome del luogo'**
  String get incomingPlaceName;

  /// No description provided for @incomingPlaceNameRequired.
  ///
  /// In it, this message translates to:
  /// **'Dai un nome al luogo.'**
  String get incomingPlaceNameRequired;

  /// No description provided for @incomingPlacePick.
  ///
  /// In it, this message translates to:
  /// **'Scegli il luogo da salvare.'**
  String get incomingPlacePick;

  /// No description provided for @incomingPlaceResults.
  ///
  /// In it, this message translates to:
  /// **'Oppure uno di questi, con indirizzo e orari'**
  String get incomingPlaceResults;

  /// No description provided for @incomingPlaceTrip.
  ///
  /// In it, this message translates to:
  /// **'Aggiungi anche a un viaggio'**
  String get incomingPlaceTrip;

  /// No description provided for @incomingPlaceNoTrip.
  ///
  /// In it, this message translates to:
  /// **'Solo ai miei luoghi'**
  String get incomingPlaceNoTrip;

  /// No description provided for @incomingPlaceDay.
  ///
  /// In it, this message translates to:
  /// **'Giornata'**
  String get incomingPlaceDay;

  /// No description provided for @incomingPlaceSaved.
  ///
  /// In it, this message translates to:
  /// **'“{name}” è nei tuoi luoghi.'**
  String incomingPlaceSaved(String name);

  /// No description provided for @incomingPlaceAdded.
  ///
  /// In it, this message translates to:
  /// **'“{name}” è nel viaggio e nei tuoi luoghi.'**
  String incomingPlaceAdded(String name);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'it':
      return AppLocalizationsIt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
