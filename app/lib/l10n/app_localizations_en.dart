// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Travel Planner';

  @override
  String get commonRetry => 'Try again';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonClose => 'Close';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get navTrips => 'Trips';

  @override
  String get navPlaces => 'Places';

  @override
  String get navUsers => 'Users';

  @override
  String get navAccount => 'Account';

  @override
  String get navNotifications => 'Alerts';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsMarkAllRead => 'Mark all as read';

  @override
  String get notificationsEmptyTitle => 'No notifications';

  @override
  String get notificationsEmptyBody =>
      'Here you’ll find other people’s changes to your trips and the expenses that involve you.';

  @override
  String get notificationsLoadMore => 'Show older';

  @override
  String notifTripChanged(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'made $count changes to the itinerary',
      one: 'changed the itinerary',
    );
    return '$actor $_temp0';
  }

  @override
  String notifMemberAdded(String actor, String role) {
    return '$actor added you to the trip ($role)';
  }

  @override
  String notifRoleChanged(String actor, String role) {
    return '$actor changed your role: $role';
  }

  @override
  String notifMemberRemoved(String actor) {
    return '$actor removed you from the trip';
  }

  @override
  String notifExpenseAdded(String actor, String subject, String amount) {
    return '$actor added the expense “$subject” ($amount)';
  }

  @override
  String notifExpenseChanged(String actor, String subject, String amount) {
    return '$actor changed the expense “$subject” ($amount)';
  }

  @override
  String notifExpenseDeleted(String actor, String subject) {
    return '$actor deleted the expense “$subject”';
  }

  @override
  String notifAttachmentAdded(String actor, String subject) {
    return '$actor uploaded “$subject”';
  }

  @override
  String notifTripDeleted(String actor) {
    return '$actor deleted the trip';
  }

  @override
  String get notifJustNow => 'just now';

  @override
  String notifMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String notifHoursAgo(int hours) {
    return '$hours h ago';
  }

  @override
  String notifYesterday(String time) {
    return 'yesterday, $time';
  }

  @override
  String get errorNoServer =>
      'Can’t reach the server. Check your connection and try again.';

  @override
  String errorGeneric(int code) {
    return 'Something went wrong (code $code). Try again.';
  }

  @override
  String get offlineNotSaved =>
      'You’re offline and this data isn’t saved on the device. Try again when you’re back online.';

  @override
  String get offlineNeedsConnection =>
      'You’re offline: this change needs a connection. While offline you can edit the details of stops, days and journeys, not ticket times.';

  @override
  String offlineEditStop(String name) {
    return 'Edit stop “$name”';
  }

  @override
  String offlineDeleteStop(String name) {
    return 'Delete stop “$name”';
  }

  @override
  String offlineEditDay(String day) {
    return 'Edit $day';
  }

  @override
  String offlineDeleteExpense(String name) {
    return 'Delete expense “$name”';
  }

  @override
  String offlineNewExpense(String name) {
    return 'New expense “$name”';
  }

  @override
  String offlineEditExpense(String name) {
    return 'Edit expense “$name”';
  }

  @override
  String get formerMember => 'Former member';

  @override
  String get loginTagline => 'Places, days and routes in a single plan.';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginHint =>
      'Sign in with your Travel Planner account, the same one used for photos: the sign-in page opens and then you come back here.';

  @override
  String get loginInviteOnly =>
      'If you don’t have an account yet, ask the administrator to create one.';

  @override
  String get loginErrorUnauthorized =>
      'Your account isn’t enabled for Travel Planner. Ask the administrator to add you.';

  @override
  String get loginErrorExpired => 'The sign-in expired. Try again.';

  @override
  String get loginErrorDisabled =>
      'Your account has been blocked by the administrator.';

  @override
  String get loginErrorUnavailable =>
      'The sign-in service isn’t responding. Try again in a few minutes.';

  @override
  String get loginErrorFailed => 'Sign-in failed. Try again.';

  @override
  String get loginErrorNetwork =>
      'Server unreachable. Check your connection and try again.';

  @override
  String get fieldEmail => 'Email';

  @override
  String get adminNever => 'Never';

  @override
  String get adminManageUsers => 'Manage users';

  @override
  String adminUsersHint(String access, String admin) {
    return 'Users and groups are managed on the users page: members of the “$access” group can sign in, members of “$admin” are administrators. An account appears here after its first sign-in. Blocking it here closes its sessions immediately.';
  }

  @override
  String get fieldName => 'Name';

  @override
  String get fieldRole => 'Role';

  @override
  String get adminLastLogin => 'Last sign-in';

  @override
  String adminLastLoginValue(String value) {
    return 'Last sign-in: $value';
  }

  @override
  String get adminActive => 'Active';

  @override
  String get roleUser => 'User';

  @override
  String get roleAdmin => 'Administrator';

  @override
  String get accountLogoutPendingTitle =>
      'Sign out without sending your changes?';

  @override
  String accountLogoutPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'There are $count changes made offline that haven’t been sent: signing out will lose them. Go back online to send them.',
      one: 'There’s one change made offline that hasn’t been sent: signing out will lose it. Go back online to send it.',
    );
    return '$_temp0';
  }

  @override
  String get accountLogoutAnyway => 'Sign out anyway';

  @override
  String get accountLogout => 'Sign out';

  @override
  String get accountLanguage => 'Language';

  @override
  String get languageSystem => 'Device';

  @override
  String get accountTheme => 'Theme';

  @override
  String get themeSystem => 'Device';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get placeCategorySight => 'Sights';

  @override
  String get placeCategoryMuseum => 'Museum';

  @override
  String get placeCategoryRestaurant => 'Restaurant';

  @override
  String get placeCategoryCafe => 'Café';

  @override
  String get placeCategoryBar => 'Bar';

  @override
  String get placeCategoryShop => 'Shop';

  @override
  String get placeCategoryPark => 'Park';

  @override
  String get placeCategoryViewpoint => 'Viewpoint';

  @override
  String get placeCategoryAccommodation => 'Accommodation';

  @override
  String get placeCategoryTransport => 'Transport';

  @override
  String get placeCategoryOther => 'Other';

  @override
  String get placesDeleteTitle => 'Delete this place?';

  @override
  String placesDeleteBody(String name) {
    return '“$name” will be removed from your places. Trip stops that use it will stay.';
  }

  @override
  String get placesAdd => 'Add place';

  @override
  String get placesSearchHint => 'Search your places';

  @override
  String get placesEmptyTitle => 'No saved places';

  @override
  String get placesEmptyBody =>
      'Save the museums, restaurants and viewpoints you want to see: you’ll find them here when you plan the days of a trip.';

  @override
  String get placesNoMatch => 'No places match your search.';

  @override
  String deleteNamed(String name) {
    return 'Delete $name';
  }

  @override
  String placesSaved(String name) {
    return '“$name” saved to your places.';
  }

  @override
  String get placesSearchOsm => 'Search OpenStreetMap';

  @override
  String get placesCollectionOptional => 'Collection (optional)';

  @override
  String get placesNoCollection => 'None';

  @override
  String get placesSearchPrompt =>
      'Type the name of a place, a street or a city.';

  @override
  String get placesNoResults => 'No results.';

  @override
  String get modeWalk => 'Walk';

  @override
  String get modeBike => 'Bike';

  @override
  String get modeCar => 'Car';

  @override
  String get modeTransit => 'Transit';

  @override
  String get modeWalkPhrase => 'on foot';

  @override
  String get modeBikePhrase => 'by bike';

  @override
  String get modeCarPhrase => 'by car';

  @override
  String get modeTransitPhrase => 'by public transport';

  @override
  String get roleViewer => 'Can view';

  @override
  String get roleEditor => 'Can edit';

  @override
  String get roleOwner => 'Owner';

  @override
  String get transitBus => 'Bus';

  @override
  String get transitTram => 'Tram';

  @override
  String get transitSubway => 'Metro';

  @override
  String get transitRail => 'Train';

  @override
  String get transitFunicular => 'Funicular';

  @override
  String get transitFerry => 'Ferry';

  @override
  String get transitWalk => 'Walk';

  @override
  String get transitCableCar => 'Cable car';

  @override
  String transitThen(Object first, Object next) {
    return '$first, then $next';
  }

  @override
  String get expenseLodging => 'Accommodation';

  @override
  String get expenseTransport => 'Transport';

  @override
  String get expenseFood => 'Food';

  @override
  String get expenseTickets => 'Tickets and visits';

  @override
  String get expenseShopping => 'Shopping';

  @override
  String get expenseOther => 'Other';

  @override
  String get tripsTitle => 'Your trips';

  @override
  String get tripsNew => 'New trip';

  @override
  String get tripsEmptyTitle => 'No trips planned';

  @override
  String get tripsEmptyBody =>
      'Create a trip with its dates: the days are set up for you, then add stops from your places.';

  @override
  String tripsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String tripsStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
    );
    return '$_temp0';
  }

  @override
  String tripsMembers(int count) {
    return '$count people';
  }

  @override
  String get tripsAvailableOffline => 'Available offline';

  @override
  String get tripsSharedEdit => 'Shared with you, you can edit it';

  @override
  String get tripsSharedView => 'Shared with you, view only';

  @override
  String get tripFormDatesHelp => 'Trip dates';

  @override
  String get tripFormConfirm => 'Confirm';

  @override
  String get tripFormNameRequired => 'Give the trip a name.';

  @override
  String get tripFormDatesRequired => 'Choose the start and end dates.';

  @override
  String get tripFormEditTitle => 'Edit trip';

  @override
  String get tripFormNameHint => 'E.g. Rome in spring';

  @override
  String get tripFormDates => 'Dates';

  @override
  String get tripFormDaysHint => 'A day is created for each date.';

  @override
  String tripFormEditDays(int count) {
    return '$count days. If you move the start, the days move along with their stops.';
  }

  @override
  String tripFormNewDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days will be created.',
      one: '1 day will be created.',
    );
    return '$_temp0';
  }

  @override
  String get tripFormCreate => 'Create trip';

  @override
  String get tripShortenTitle => 'Shorten the trip?';

  @override
  String tripShortenDays(String dates) {
    return 'With the new dates the days on $dates are removed.';
  }

  @override
  String get tripShortenLost => 'These are deleted:';

  @override
  String tripShortenDiary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count diary entries',
      one: '1 diary entry',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenNotes => 'title and notes of the day';

  @override
  String tripShortenLodgings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stays',
      one: '1 stay',
    );
    return '$_temp0';
  }

  @override
  String tripShortenTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count journeys',
      one: '1 journey',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenUnlinked => 'These stay in the trip, without a day:';

  @override
  String tripShortenExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '$_temp0';
  }

  @override
  String tripShortenDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0';
  }

  @override
  String tripShortenProposals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proposals',
      one: '1 proposal',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenHint =>
      'To keep them, cancel and first move them to a day that stays.';

  @override
  String get tripShortenConfirm => 'Shorten';

  @override
  String get membersTitle => 'People';

  @override
  String get membersIntro =>
      'Everyone on the trip can see it. Editors add and move stops; the owner also manages who’s on the trip.';

  @override
  String get membersAddPerson => 'Add someone';

  @override
  String get membersNeedsAccount =>
      'They need an account already: accounts are created by the administrator.';

  @override
  String get membersAdd => 'Add';

  @override
  String membersYou(String name) {
    return '$name (you)';
  }

  @override
  String membersChangeRole(String name) {
    return 'Change role of $name';
  }

  @override
  String get membersLeave => 'Leave trip';

  @override
  String get membersRemove => 'Remove from trip';

  @override
  String get membersLeaveShort => 'Leave';

  @override
  String get tripSomeoneElse => 'Someone else';

  @override
  String tripUpdatedBy(String name) {
    return '$name updated the trip';
  }

  @override
  String get tripDeletedTitle => 'This trip was deleted';

  @override
  String get tripRevokedTitle => 'You’re no longer on this trip';

  @override
  String get tripDeletedBody =>
      'An owner deleted the trip with all its days and stops.';

  @override
  String get tripRevokedBody =>
      'An owner removed you from the trip: you can no longer see it.';

  @override
  String get tripBackToTrips => 'Back to trips';

  @override
  String get tripDeleteTitle => 'Delete this trip?';

  @override
  String tripDeleteBody(String name) {
    return '“$name” will be deleted with all its days and stops, for everyone on the trip.';
  }

  @override
  String get tripDelete => 'Delete trip';

  @override
  String get tripShowStops => 'Stops';

  @override
  String get tripShowMap => 'Map';

  @override
  String get tripSectionPlan => 'Itinerary';

  @override
  String get tripSectionBudget => 'Expenses';

  @override
  String get tripSectionDocuments => 'Documents';

  @override
  String get tripSectionPhotos => 'Photos';

  @override
  String get photosOffTitle => 'Photos not enabled';

  @override
  String get photosOffBody =>
      'This server is not connected to Immich: whoever runs it can enable it by following the guide.';

  @override
  String get photosLoadFailed => 'Couldn’t load the photos.';

  @override
  String get photosEmptyTitle => 'No photos yet';

  @override
  String get photosEmptyBody =>
      'Add the trip’s photos: they go into an Immich album shared with the participants and are sorted here by day and stop.';

  @override
  String get photosAdd => 'Add photos';

  @override
  String photosUploading(int done, int total) {
    return 'Uploading $done of $total…';
  }

  @override
  String photosUploaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos uploaded',
      one: '1 photo uploaded',
      zero: 'No photos uploaded',
    );
    return '$_temp0';
  }

  @override
  String photosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files are',
      one: '1 file is',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'were',
      one: 'was',
    );
    return '$_temp0 over $mb MB and $_temp1 not uploaded.';
  }

  @override
  String videosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count videos are',
      one: '1 video is',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'were',
      one: 'was',
    );
    return '$_temp0 over $mb MB and $_temp1 not uploaded.';
  }

  @override
  String get photosOpenImmich => 'Open in Immich';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get photosHint =>
      'With the Immich app you can also add photos straight to the shared album: place and time stay those of the shot.';

  @override
  String get photosElsewhere => 'During the day';

  @override
  String get photosOutside => 'Outside the trip dates';

  @override
  String get photosByDay => 'By day';

  @override
  String get photosByPerson => 'By person';

  @override
  String get photosUnknownPerson => 'Other photos';

  @override
  String get photosDerivedLocation => 'location of the stop';

  @override
  String get photosGroupingReadOnly => 'Chosen by whoever can edit the trip';

  @override
  String get photosOpenOriginal => 'Open original';

  @override
  String get photosPlayVideo => 'Watch video';

  @override
  String tripSectionDocumentsCount(int count) {
    return 'Documents ($count)';
  }

  @override
  String tripSavedToday(String time) {
    return 'Data from $time';
  }

  @override
  String tripSavedOn(String date, String time) {
    return 'Data from $date, $time';
  }

  @override
  String get tripMoreActions => 'More actions';

  @override
  String get tripMenuEdit => 'Edit name and dates';

  @override
  String get tripMenuLodgings => 'Accommodation';

  @override
  String get tripMenuOfflineMap => 'Offline map';

  @override
  String get tripMenuExport => 'Export';

  @override
  String get tripMenuCopy => 'Duplicate';

  @override
  String get copyTripTitle => 'Duplicate trip';

  @override
  String get copyTripIntro =>
      'A new trip with the same days, stops and accommodation, starting on another date. Participants, expenses and documents are not copied.';

  @override
  String copyTripDefaultName(String name) {
    return 'Copy of $name';
  }

  @override
  String get copyTripStart => 'Start date';

  @override
  String get copyTripStartRequired => 'Choose when the copy starts.';

  @override
  String get copyTripSubmit => 'Duplicate';

  @override
  String copyTripDone(String name) {
    return 'Created “$name”';
  }

  @override
  String get dayCopy => 'Copy day';

  @override
  String dayNumber(int day) {
    return 'Day $day';
  }

  @override
  String get copyDayTitle => 'Copy day';

  @override
  String copyDayIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The $count stops are added',
      one: 'The stop is added',
    );
    return '$_temp0 at the end of the chosen day, with their legs and fixed times.';
  }

  @override
  String get copyDayTrip => 'Trip';

  @override
  String get copyDayDay => 'Day';

  @override
  String get copyDayAppendHint =>
      'If the day is empty it also takes the title, notes, start time and mode.';

  @override
  String get copyDayNoTrips =>
      'You have no trips you can edit: duplicate this trip to get your own.';

  @override
  String get copyDayLoadFailed => 'Couldn’t load the days of this trip.';

  @override
  String get copyDaySubmit => 'Copy';

  @override
  String copyDayDone(int day) {
    return 'Stops copied to day $day';
  }

  @override
  String copyDayDoneOther(int day, String name) {
    return 'Stops copied to day $day of “$name”';
  }

  @override
  String get exportTitle => 'Export the trip';

  @override
  String get exportPdf => 'Itinerary as PDF';

  @override
  String get exportPdfHint =>
      'Days, times, legs and accommodation, to print or keep on your phone';

  @override
  String get exportCalendar => 'Calendar (.ics)';

  @override
  String get exportCalendarHint =>
      'Stops and accommodation in Google Calendar, Outlook, Apple Calendar…';

  @override
  String get exportGpx => 'GPX tracks';

  @override
  String get exportGpxHint =>
      'Routes and stops for OsmAnd, Organic Maps, Komoot…';

  @override
  String get exportNote =>
      'The file reflects the trip as it is now: export again after changes.';

  @override
  String get exportOffline => 'You need a connection to export.';

  @override
  String get exportFailed => 'Couldn’t open the exported file.';

  @override
  String get tripReadOnly => 'View only';

  @override
  String get tripSavedCopyHint =>
      'Copy saved on this device: other people’s changes will arrive when you’re back online.';

  @override
  String get tripLodgingsSet => 'Add where you’re staying';

  @override
  String get tripLodgingsManage => 'Manage';

  @override
  String get tripLodgingsSeeAll => 'See all';

  @override
  String get tripNoStops => 'No stops';

  @override
  String get tripMapEmpty =>
      'The day’s stops will appear here, with the routes between them.';

  @override
  String offlineToSendShort(int count) {
    return '$count to send';
  }

  @override
  String offlineToSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes to send',
      one: '1 change to send',
    );
    return '$_temp0';
  }

  @override
  String get offlineBarShort => 'You’re offline';

  @override
  String get offlineBar =>
      'You’re offline. You’re using the data saved on this device; changes to stop and day details will be sent when you’re back online.';

  @override
  String get offlineSendingShort => 'Sending changes…';

  @override
  String get offlineSending => 'Sending changes made offline…';

  @override
  String get offlineServerUnreachable => 'The server still can’t be reached.';

  @override
  String offlineSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sent $count changes made offline',
      one: 'Sent the change made offline',
    );
    return '$_temp0';
  }

  @override
  String offlineRejectedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes made offline weren’t applied',
      one: 'A change made offline wasn’t applied',
    );
    return '$_temp0';
  }

  @override
  String offlineOthersSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The other $count were sent.',
      one: 'One more was sent.',
    );
    return '$_temp0';
  }

  @override
  String get offlineRejectedHint =>
      'The trip now shows the latest data: you can redo the changes if you still need them.';

  @override
  String get commonGotIt => 'Got it';

  @override
  String liveInTrip(String name) {
    return '$name is on the trip';
  }

  @override
  String liveViewingDay(String name, int day, String date) {
    return '$name is looking at day $day ($date)';
  }

  @override
  String liveNotConnected(String name) {
    return '$name · not connected';
  }

  @override
  String get liveReconnecting => 'Reconnecting…';

  @override
  String get liveOffHint =>
      'Other people’s changes will appear when the connection is back. Yours are saved as usual.';

  @override
  String get liveOff => 'Live updates off';

  @override
  String get offlineMapInterrupted =>
      'Download interrupted. Check your connection and try again.';

  @override
  String get omPreparing => 'Preparing the download…';

  @override
  String get omDownloading => 'Downloading the map';

  @override
  String omProgress(String done, String total) {
    return '$done of $total';
  }

  @override
  String get omCanClose => 'You can close this window: the download continues.';

  @override
  String get omCancelDownload => 'Cancel download';

  @override
  String omDownloadedAt(String date, String time) {
    return 'Downloaded $date at $time';
  }

  @override
  String omOnDevice(String size) {
    return '$size on this device';
  }

  @override
  String get omStale =>
      'You added places after the download: update the map to see them offline too.';

  @override
  String get omCoverage =>
      'Stops, accommodation and the streets around them work offline; the rest of the area with less detail.';

  @override
  String get omUpdate => 'Update';

  @override
  String get omIntro =>
      'Download the map of the trip’s places to your phone so you can use it offline: the streets around stops and accommodation and, with less detail, the rest of the area.';

  @override
  String get omNoPlaces =>
      'Add stops or accommodation to download the map of their area.';

  @override
  String get omNeedsConnection => 'You need a connection to download the map.';

  @override
  String get omComputing => 'Working out the size…';

  @override
  String omSize(String size) {
    return 'About $size.';
  }

  @override
  String get omDownload => 'Download';

  @override
  String get routeGone => 'This leg no longer exists.';

  @override
  String routeMaxWaypoints(int count) {
    return 'At most $count waypoints per leg.';
  }

  @override
  String get routeRemovePoint => 'Remove this point';

  @override
  String get routeEstimateSuffix => ' (estimate)';

  @override
  String get routeTapToAdd =>
      'Tap the map where you want to pass through: the route is recalculated.';

  @override
  String routeTapToEdit(int count) {
    return 'Tap a white point to remove it, or the map to add another (at most $count).';
  }

  @override
  String get routeClearAll => 'Remove all points';

  @override
  String get commonDone => 'Done';

  @override
  String routeTitle(String name) {
    return 'Route to $name';
  }

  @override
  String get addStopTitle => 'Add stop';

  @override
  String get addStopUsed => 'Already on this day';

  @override
  String get addStopMine => 'My places';

  @override
  String get addStopSearchNew => 'Find new';

  @override
  String get addStopFilterHint => 'Filter by name or address';

  @override
  String get addStopSearchHint => 'E.g. Colosseum, Trastevere, Via del Corso';

  @override
  String get addStopNoSaved =>
      'You don’t have any saved places yet. Switch to “Find new” to find one on OpenStreetMap.';

  @override
  String get addStopNoMatch => 'No saved place matches. Try “Find new”.';

  @override
  String get addStopTypeMore =>
      'Type at least two letters: the place you choose is also saved to your places.';

  @override
  String get addStopNoResults =>
      'No results. Try another name or add the city.';

  @override
  String stopMoved(String name, String date) {
    return '“$name” moved to $date.';
  }

  @override
  String stopRemoved(String name) {
    return '“$name” removed from the day.';
  }

  @override
  String get dayFreeTitle => 'Free day';

  @override
  String get dayFreeBodyEdit =>
      'Add stops from your saved places or by searching OpenStreetMap: the times are worked out for you.';

  @override
  String get dayFreeBody => 'There are no stops on this day yet.';

  @override
  String dayHeading(int day, String date) {
    return 'Day $day, $date';
  }

  @override
  String get dayUntitled => 'Untitled day';

  @override
  String get dayEdit => 'Edit day';

  @override
  String dayStartsAt(String time) {
    return 'Starts $time';
  }

  @override
  String dayDefaultMode(String mode) {
    return 'Mostly $mode';
  }

  @override
  String dayExpectedEnd(String time) {
    return 'Expected end $time';
  }

  @override
  String dayExpectedArrival(String time) {
    return 'Expected arrival $time';
  }

  @override
  String nextDaySuffix(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: ' (after $days days)',
      one: ' (next day)',
    );
    return '$_temp0';
  }

  @override
  String dayTravelTime(String duration) {
    return '$duration travelling';
  }

  @override
  String get dayEstimatedSuffix => ' (estimated)';

  @override
  String get dayPartlyEstimatedSuffix => ' (partly estimated)';

  @override
  String dayLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count times missed',
      one: '1 time missed',
    );
    return '$_temp0';
  }

  @override
  String dayClosed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops outside opening hours',
      one: '1 stop outside opening hours',
    );
    return '$_temp0';
  }

  @override
  String get weatherClear => 'Clear';

  @override
  String get weatherPartlyCloudy => 'Partly cloudy';

  @override
  String get weatherCloudy => 'Cloudy';

  @override
  String get weatherFog => 'Fog';

  @override
  String get weatherDrizzle => 'Drizzle';

  @override
  String get weatherRain => 'Rain';

  @override
  String get weatherShowers => 'Showers';

  @override
  String get weatherSnow => 'Snow';

  @override
  String get weatherThunderstorm => 'Thunderstorm';

  @override
  String weatherRainChance(int percent) {
    return 'rain $percent%';
  }

  @override
  String weatherAt(String place) {
    return 'Forecast for $place';
  }

  @override
  String weatherSource(String source) {
    return 'Weather: $source';
  }

  @override
  String weatherOutdoor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rain likely: consider moving the $count outdoor stops',
      one: 'Rain likely: consider moving the outdoor stop',
    );
    return '$_temp0';
  }

  @override
  String get dayOptimize => 'Optimise the order';

  @override
  String get anchorSuggested => 'Suggested from accommodation';

  @override
  String get anchorLodging => 'Chosen accommodation';

  @override
  String get anchorPoint => 'Chosen point';

  @override
  String get anchorStart => 'Start';

  @override
  String get anchorEnd => 'End';

  @override
  String stopAt(String time) {
    return 'At $time';
  }

  @override
  String stopLate(String duration) {
    return 'Arrives $duration after the set time';
  }

  @override
  String stopWait(String duration) {
    return '$duration free before this stop';
  }

  @override
  String get stopActions => 'Stop actions';

  @override
  String get stopEdit => 'Edit';

  @override
  String get stopMove => 'Move to another day';

  @override
  String get stopRemove => 'Remove from day';

  @override
  String get dragToReorder => 'Drag to reorder';

  @override
  String openingHoursSuffix(String hours) {
    return ' (hours that day: $hours)';
  }

  @override
  String openingBefore(String time) {
    return 'Arrives before opening: opens at $time';
  }

  @override
  String openingClosesDuring(String time) {
    return 'Closes at $time, before the visit ends';
  }

  @override
  String get openingAfter => 'Arrives after closing';

  @override
  String get estimateDisabled =>
      'Routing isn’t enabled on the server: time estimated from the straight-line distance.';

  @override
  String get estimateUnavailable =>
      'The routing service isn’t responding: time estimated from the straight-line distance. Open it again later for the real route.';

  @override
  String get estimateNoRoute =>
      'No route found with this mode: time estimated from the straight-line distance.';

  @override
  String get estimatePending =>
      'Route being calculated: for now, a time estimated from the straight-line distance.';

  @override
  String get estimate => 'estimate';

  @override
  String get legIndicativeTimes => 'Approximate times';

  @override
  String legDepartArrive(String departure, String arrival) {
    return 'Leave $departure, arrive $arrival';
  }

  @override
  String legUseDayMode(String mode) {
    return 'Use the day’s mode ($mode)';
  }

  @override
  String get legBeyondCalendar =>
      'Approximate times: the date is beyond the operator’s published timetable, so services from the same weekday are used.';

  @override
  String get legPickStreets => 'Choose streets on the map';

  @override
  String legEditWaypoints(int count) {
    return 'Edit waypoints ($count)';
  }

  @override
  String get legRoute => 'Route';

  @override
  String get legRoutes => 'Possible routes';

  @override
  String get legHowToGetThere => 'How to get there';

  @override
  String legTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String get legRecommended => 'Recommended route';

  @override
  String legAlternative(int n) {
    return 'Alternative $n';
  }

  @override
  String stepWalkTo(String place) {
    return 'Walk to $place';
  }

  @override
  String stepTowards(String headsign) {
    return ' towards $headsign';
  }

  @override
  String stepBoardAlight(String from, String to) {
    return 'Board at $from, get off at $to';
  }

  @override
  String get stepStop => 'stop';

  @override
  String get optApplied =>
      'New order applied: times and legs have been recalculated.';

  @override
  String get optNoStops => 'This day has no stops.';

  @override
  String optIntro(String mode) {
    return 'The order that cuts down travel $mode, respecting set times and opening hours. Nothing changes until you apply it.';
  }

  @override
  String optStartFrom(String name) {
    return 'Start from $name';
  }

  @override
  String optArriveAt(String name) {
    return 'Arrive at $name';
  }

  @override
  String optFinishAt(String name) {
    return 'Finish at $name';
  }

  @override
  String get optProposed => 'Suggested order';

  @override
  String get optCurrent => 'Current order';

  @override
  String get optEstimated =>
      'Times estimated from the straight-line distance: the routing service isn’t available.';

  @override
  String get optKeepCurrent => 'Keep the current order';

  @override
  String get optApply => 'Apply';

  @override
  String get optAlreadyBest =>
      'The current order is already the best one found.';

  @override
  String get optTravelling => 'Travelling';

  @override
  String get optDayEnd => 'End of the day';

  @override
  String optArrivalAt(String name) {
    return 'Arrival at $name';
  }

  @override
  String get optLate => 'Delay on set times';

  @override
  String get optClosed => 'Stops outside opening hours';

  @override
  String optWasNumber(int n) {
    return 'was number $n';
  }

  @override
  String optLateBy(String duration) {
    return '$duration late';
  }

  @override
  String get optOutsideHours => 'outside opening hours';

  @override
  String lodgingNights(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nights',
      one: '1 night',
    );
    return '$_temp0, from $from to $to';
  }

  @override
  String get lodgingsIntro =>
      'Your accommodation becomes the suggested start the next morning and the end of the evening, including when optimising the order. You can choose another point for any day.';

  @override
  String get lodgingsNone => 'No accommodation added.';

  @override
  String lodgingsUncovered(String dates) {
    return 'No accommodation on the night of $dates';
  }

  @override
  String get lodgingsAdd => 'Add accommodation';

  @override
  String get lodgingWhere => 'Where are you staying?';

  @override
  String get lodgingWhereHint => 'Hotel, apartment, campsite…';

  @override
  String get lodgingPlaceRequired => 'Choose where the accommodation is.';

  @override
  String lodgingRemoved(String name) {
    return '“$name” removed from accommodation.';
  }

  @override
  String get lodgingNew => 'New accommodation';

  @override
  String get lodgingEdit => 'Edit accommodation';

  @override
  String get lodgingPickPlace => 'Choose the place';

  @override
  String get lodgingPickPlaceHint =>
      'From your places or by searching OpenStreetMap';

  @override
  String get lodgingTapToChange => 'Tap to change';

  @override
  String get lodgingFirstNight => 'First night';

  @override
  String get lodgingNightsField => 'Nights';

  @override
  String lodgingCheckout(String date) {
    return 'Check-out $date';
  }

  @override
  String get lodgingNotes => 'Notes (booking, check-in times…)';

  @override
  String get planClearTime => 'Clear time';

  @override
  String get dayTitleField => 'Title';

  @override
  String get dayTitleHint => 'E.g. Ancient Rome';

  @override
  String get dayStartTime => 'Start time';

  @override
  String get dayStartTimeHelp => 'Stop times are counted from here.';

  @override
  String get dayModeField => 'Getting around';

  @override
  String get dayModeHelp => 'Applies to legs without a chosen mode.';

  @override
  String get dayStartFrom => 'Start from';

  @override
  String get dayEndAt => 'End the evening at';

  @override
  String get fieldNotes => 'Notes';

  @override
  String get anchorCustomHint => 'Any point, e.g. a stop on a road trip';

  @override
  String get anchorNoLodgings =>
      'Add accommodation to get a suggested start and end.';

  @override
  String get anchorAutoNone => 'Suggested (no accommodation)';

  @override
  String anchorAuto(String name) {
    return 'Suggested: $name';
  }

  @override
  String get anchorOther => 'Another point…';

  @override
  String get anchorNone => 'None: from the first to the last stop';

  @override
  String get stopNameRequired => 'The name is required.';

  @override
  String get stopEditTitle => 'Edit stop';

  @override
  String get stopDuration => 'Visit length';

  @override
  String get stopFixedTime => 'Set time (optional)';

  @override
  String get stopFixedTimeHelp =>
      'For booked visits or appointments: the stop won’t start before this time.';

  @override
  String get stopArrivalTime => 'Arrival time';

  @override
  String get stopOpeningHours => 'Opening hours';

  @override
  String get stopOpeningHoursHelp =>
      'Optional, in OpenStreetMap format: e.g. Mo-Fr 09:00-13:00,15:00-19:00; Sa 10:00-13:00';

  @override
  String get stopNotesHint => 'Tickets, bookings, things not to miss';

  @override
  String get moveTo => 'Move to';

  @override
  String dayStopsLower(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
      zero: 'no stops',
    );
    return '$_temp0';
  }

  @override
  String docTooLarge(String name) {
    return '“$name” is over 20 MB: upload a smaller version.';
  }

  @override
  String get docUpload => 'Upload document';

  @override
  String get docEmptyTitle => 'No documents';

  @override
  String get docEmptyBodyEdit =>
      'Upload tickets, bookings and maps (PDF, images, text or boarding passes, up to 20 MB): everyone on the trip will have them to hand.';

  @override
  String get docEmptyBody =>
      'Tickets and bookings uploaded by people on the trip will appear here.';

  @override
  String docCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0';
  }

  @override
  String docLinkExpense(String name) {
    return 'Expense: $name';
  }

  @override
  String docLinkLodging(String name) {
    return 'Accommodation: $name';
  }

  @override
  String docLinkDay(int day, String name) {
    return 'Day $day, $name';
  }

  @override
  String docOpenFailed(String name) {
    return 'Couldn’t open “$name”.';
  }

  @override
  String get docDeleteTitle => 'Delete this document?';

  @override
  String docDeleteBody(String name) {
    return '“$name” will be deleted for everyone on the trip.';
  }

  @override
  String docDeleted(String name) {
    return '“$name” deleted.';
  }

  @override
  String docMeta(String size, String name, String date) {
    return '$size, uploaded by $name $date';
  }

  @override
  String get docActions => 'Document actions';

  @override
  String get docOpen => 'Open';

  @override
  String get docDownload => 'Download';

  @override
  String get docLinkTo => 'Link to…';

  @override
  String docUploaded(String name) {
    return '“$name” uploaded.';
  }

  @override
  String get docWholeTrip => 'Whole trip';

  @override
  String get docLinkTitle => 'Link the document';

  @override
  String get docLinkedTo => 'Linked to';

  @override
  String get docLinkedToHelp =>
      'You’ll find it next to the day, stop or expense';

  @override
  String get docUploading => 'Uploading…';

  @override
  String get docUploadShort => 'Upload';

  @override
  String get expenseAdd => 'Add expense';

  @override
  String get expenseEmptyTitle => 'No expenses recorded';

  @override
  String get expenseEmptyBodyEdit =>
      'Record accommodation, tickets and meals as you go: you’ll see what the trip costs and who owes whom.';

  @override
  String get expenseEmptyBody =>
      'When people on the trip record expenses, you’ll find the total and who owes whom here.';

  @override
  String get expenseFab => 'Expense';

  @override
  String get budgetTotal => 'Total spent';

  @override
  String budgetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '$_temp0';
  }

  @override
  String budgetPerPerson(String amount) {
    return '$amount each';
  }

  @override
  String get budgetByCategory => 'By category';

  @override
  String get budgetBalances => 'Balances';

  @override
  String budgetFormerMember(String name) {
    return '$name (no longer on the trip)';
  }

  @override
  String budgetPaidShare(String paid, String share) {
    return 'Paid $paid, share $share';
  }

  @override
  String budgetGave(String amount) {
    return 'gave $amount';
  }

  @override
  String budgetReceived(String amount) {
    return 'received $amount';
  }

  @override
  String get budgetEven => 'settled';

  @override
  String get budgetSettled => 'All settled up';

  @override
  String get budgetToSettle => 'To settle up';

  @override
  String get budgetNobodyOwes => 'Nobody owes anything.';

  @override
  String get budgetGivesTo => ' pays ';

  @override
  String get expenseSettlement => 'Reimbursement';

  @override
  String get budgetClosed => 'Accounts closed';

  @override
  String get budgetClosedHint => 'All reimbursements have been marked as paid.';

  @override
  String get budgetReimbursements => 'Recorded reimbursements';

  @override
  String get settleOne => 'Mark as paid';

  @override
  String get settleAll => 'Mark all';

  @override
  String get settleOneTitle => 'Mark as paid?';

  @override
  String get settleAllTitle => 'Mark all as paid?';

  @override
  String settleLine(String from, String amount, String to) {
    return '$from gave $amount to $to';
  }

  @override
  String get settleHint =>
      'The reimbursement counts in the balances (not in the total spent) and can be undone.';

  @override
  String get settleConfirm => 'Mark as paid';

  @override
  String settleDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reimbursements recorded',
      one: 'Reimbursement recorded',
    );
    return '$_temp0';
  }

  @override
  String settlementDescription(String from, String to) {
    return 'Reimbursement from $from to $to';
  }

  @override
  String get settleUndo => 'Undo reimbursement';

  @override
  String get settleUndoTitle => 'Undo the reimbursement?';

  @override
  String notifSettlementAdded(String actor, String subject, String amount) {
    return '$actor marked as paid: $subject ($amount)';
  }

  @override
  String get docWholeTripGroup => 'Whole trip';

  @override
  String listAnd(String rest, String last) {
    return '$rest and $last';
  }

  @override
  String get expenseSplitAll => 'split between everyone';

  @override
  String expenseSplitOnly(String name) {
    return 'just for $name';
  }

  @override
  String expenseSplitBetween(String names) {
    return 'split between $names';
  }

  @override
  String expensePaidBy(String name) {
    return 'Paid by $name';
  }

  @override
  String get formerSuffix => ' (former)';

  @override
  String get expenseErrDescription => 'Say what it’s for.';

  @override
  String get expenseErrAmount => 'Invalid amount, e.g. 12.50.';

  @override
  String get expenseErrRate => 'Enter the exchange rate.';

  @override
  String get expenseErrPaidBy => 'Who paid?';

  @override
  String get expenseErrSplit => 'Choose at least one person.';

  @override
  String expenseDeleted(String name) {
    return '“$name” deleted from expenses.';
  }

  @override
  String get expenseNew => 'New expense';

  @override
  String get expenseEdit => 'Edit expense';

  @override
  String get expenseDelete => 'Delete expense';

  @override
  String get expenseDescription => 'Description';

  @override
  String get expenseDescriptionHint => 'E.g. Dinner in Trastevere';

  @override
  String get expenseAmount => 'Amount';

  @override
  String get expenseCurrency => 'Currency';

  @override
  String expenseRate(String from, String to) {
    return 'Exchange rate: 1 $from in $to';
  }

  @override
  String get expenseRateHelp => 'The exchange rate on the day of the expense';

  @override
  String expenseRateEcb(String date) {
    return 'ECB rate of $date';
  }

  @override
  String expenseRateEcbOffline(String date) {
    return 'Last known ECB rate, of $date (offline)';
  }

  @override
  String expenseRateEcbEquals(String source, String amount) {
    return '$source: equal to $amount';
  }

  @override
  String expenseRateEquals(String amount) {
    return 'Equal to $amount';
  }

  @override
  String get expenseCategory => 'Category';

  @override
  String get expensePaidByField => 'Paid by';

  @override
  String get expenseSplitField => 'Split between';

  @override
  String get expenseEveryone => 'Everyone';

  @override
  String get expenseOnePerson => 'All paid by one person';

  @override
  String expenseAboutEach(String amount) {
    return 'About $amount each';
  }

  @override
  String get expenseDayOptional => 'Day (optional)';

  @override
  String get expenseStopOptional => 'Stop (optional)';

  @override
  String get expenseNoStop => 'No particular stop';

  @override
  String get openingClosed => 'Closed on this day';

  @override
  String get tripAllTrips => 'All trips';

  @override
  String coverageOutside(int count, String regions) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places in this trip are outside the covered areas',
      one: 'One place in this trip is outside the covered areas',
    );
    return '$_temp0 ($regions)';
  }

  @override
  String get coverageRouting => 'travel times there are estimates.';

  @override
  String get coverageMap =>
      'the map there is less detailed and can’t be downloaded for offline use.';

  @override
  String get coverageBoth =>
      'travel times there are estimates and the map is less detailed.';

  @override
  String coveragePlaces(String places) {
    return 'Outside: $places';
  }

  @override
  String coverageMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more',
      one: 'one more',
    );
    return '$_temp0';
  }

  @override
  String get coverageHide => 'Hide';

  @override
  String get receiptTake => 'From receipt';

  @override
  String get receiptTakeFab => 'Receipt';

  @override
  String get receiptTakeFailed =>
      'The photo couldn’t be taken: enter the expense by hand.';

  @override
  String get receiptPhoto => 'Receipt photo';

  @override
  String get receiptAttach => 'Attach the photo to the expense';

  @override
  String receiptUploadLabel(String name) {
    return 'Receipt photo “$name”';
  }

  @override
  String get splitModeEqual => 'Equally';

  @override
  String get splitModeShares => 'Shares';

  @override
  String get splitModeAmounts => 'Amounts';

  @override
  String expenseSplitByShares(String split) {
    return '$split, by shares';
  }

  @override
  String expenseSplitByAmounts(String split) {
    return '$split, by amounts';
  }

  @override
  String expenseSharesSuffix(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'shares',
      one: 'share',
    );
    return '$_temp0';
  }

  @override
  String get expenseErrShares =>
      'Give each person a share greater than zero (e.g. 1, 2 or 0.5).';

  @override
  String get expenseErrAmounts =>
      'The amounts for each person must add up to the expense total.';

  @override
  String get expenseAmountsOk => 'The amounts add up to the total.';

  @override
  String expenseAmountsLeft(String amount) {
    return '$amount left to reach the total.';
  }

  @override
  String expenseAmountsOver(String amount) {
    return 'The amounts exceed the total by $amount.';
  }

  @override
  String photosQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos queued: they will be sent when you’re back online.',
      one: '1 photo queued: it will be sent when you’re back online.',
    );
    return '$_temp0';
  }

  @override
  String photosPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos waiting to be sent',
      one: '1 photo waiting to be sent',
    );
    return '$_temp0';
  }

  @override
  String get photosSendNow => 'Send now';

  @override
  String photoUploadLabel(String name) {
    return 'Photo “$name”';
  }

  @override
  String get photosGrid => 'List';

  @override
  String get photosMap => 'Map';

  @override
  String photosWithoutPosition(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos without a location are not on the map.',
      one: '1 photo without a location is not on the map.',
    );
    return '$_temp0';
  }

  @override
  String get tripSectionLists => 'Lists';

  @override
  String get checklistTodo => 'To do';

  @override
  String get checklistPacking => 'Packing';

  @override
  String checklistProgress(int done, int total) {
    return '$done of $total';
  }

  @override
  String get checklistAddTodo => 'Add a to-do';

  @override
  String get checklistAddPacking => 'Add something to pack';

  @override
  String get checklistMoreDetails => 'More details';

  @override
  String get checklistEmptyTodo =>
      'Bookings, tickets, insurance: write down what needs doing and share out the jobs.';

  @override
  String get checklistEmptyPacking =>
      'Nothing packed yet. An item “for everyone”, like your ID, is ticked by each person for themselves.';

  @override
  String get checklistEmptyReadOnly => 'This list is still empty.';

  @override
  String get checklistPerPerson => 'For everyone';

  @override
  String get checklistPerPersonHint =>
      'Everyone ticks it for themselves, like your ID.';

  @override
  String checklistPerPersonCount(int done, int total) {
    return 'For everyone: $done of $total';
  }

  @override
  String checklistAssignee(String name) {
    return '$name is on it';
  }

  @override
  String checklistDue(String date) {
    return 'By $date';
  }

  @override
  String checklistDoneBy(String name) {
    return 'Done by $name';
  }

  @override
  String get checklistNew => 'New item';

  @override
  String get checklistEdit => 'Edit item';

  @override
  String get checklistText => 'Item';

  @override
  String get checklistAssigneeLabel => 'Who’s on it';

  @override
  String get checklistNobody => 'Nobody in particular';

  @override
  String get checklistDueLabel => 'Due date';

  @override
  String get checklistNoDue => 'No due date';

  @override
  String get checklistDelete => 'Delete item';

  @override
  String checklistDeleted(String name) {
    return '“$name” removed from the lists';
  }

  @override
  String get checklistErrText => 'Write the item.';

  @override
  String offlineNewChecklistItem(String name) {
    return 'New item “$name”';
  }

  @override
  String offlineEditChecklistItem(String name) {
    return 'Edit of item “$name”';
  }

  @override
  String offlineDeleteChecklistItem(String name) {
    return 'Deletion of item “$name”';
  }

  @override
  String offlineCheckItem(String name) {
    return 'Tick on “$name”';
  }

  @override
  String offlineUncheckItem(String name) {
    return 'Tick removed from “$name”';
  }

  @override
  String get offlineReorderChecklist => 'New list order';

  @override
  String notifChecklistAssigned(String actor, String subject) {
    return '$actor put you in charge of “$subject”';
  }

  @override
  String get budgetPlanTitle => 'Planned budget';

  @override
  String get budgetPlanSet => 'Set a budget';

  @override
  String get budgetPlanEdit => 'Edit the budget';

  @override
  String get budgetPlanHelp =>
      'How much you plan to spend, agreed together before leaving. It is compared with the expenses as they come in.';

  @override
  String get budgetPlanForGroup => 'For the group';

  @override
  String get budgetPlanForPerson => 'Per person';

  @override
  String get budgetPlanTotal => 'Total';

  @override
  String get budgetPlanByCategory => 'By category';

  @override
  String get budgetPlanByCategoryHelp =>
      'Optional. Without a total, the budget is the sum of the categories.';

  @override
  String get budgetPlanRemove => 'Remove the budget';

  @override
  String get budgetPlanErrAmount =>
      'Amounts must be greater than zero, with at most two decimals.';

  @override
  String get budgetPlanErrEmpty => 'Enter the total or at least one category.';

  @override
  String get budgetPlanGroupNote => 'For the group';

  @override
  String budgetPlanPerPersonNote(String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '1 person',
    );
    return '$amount per person, $_temp0';
  }

  @override
  String budgetPlanGroupEquivalent(String amount, int count) {
    return '$amount for the group ($count people)';
  }

  @override
  String budgetPlanPersonEquivalent(String amount) {
    return '$amount per person';
  }

  @override
  String budgetPlanSpentOf(String spent, String planned) {
    return 'Spent $spent of $planned';
  }

  @override
  String budgetPlanLeft(String amount) {
    return '$amount left';
  }

  @override
  String budgetPlanOver(String amount) {
    return 'Over by $amount';
  }

  @override
  String budgetPlanForecast(String amount) {
    return 'At this pace, $amount by the end of the trip';
  }

  @override
  String get offlineEditBudget => 'Budget change';

  @override
  String notifBudgetAlmostReached(String amount) {
    return 'Expenses have passed 90% of the budget ($amount)';
  }

  @override
  String notifBudgetExceeded(String amount) {
    return 'Expenses have gone over the budget ($amount)';
  }

  @override
  String get tripSectionProposals => 'Proposals';

  @override
  String get proposalsIntro =>
      'Ask the group and decide together: everyone votes and the choice can become a stop.';

  @override
  String get proposalsNew => 'New proposal';

  @override
  String get proposalsEmptyTitle => 'No proposals';

  @override
  String get proposalsEmptyBody =>
      'Suggest where to have dinner, what to visit or how to get around: the others vote and the choice can become a stop.';

  @override
  String get proposalsOpen => 'To vote on';

  @override
  String get proposalsClosed => 'Decided';

  @override
  String proposalBy(String name) {
    return 'Proposed by $name';
  }

  @override
  String proposalDeadline(String date) {
    return 'Voting until $date';
  }

  @override
  String get proposalExpired => 'Expired: to be closed';

  @override
  String get proposalMultiple => 'Multiple choice';

  @override
  String proposalVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votes',
      one: '1 vote',
      zero: 'no votes',
    );
    return '$_temp0';
  }

  @override
  String proposalVoters(int voters, int members) {
    return '$voters of $members have voted';
  }

  @override
  String get proposalAddOption => 'Add an option';

  @override
  String get proposalClose => 'Close';

  @override
  String get proposalCloseTitle => 'Close the proposal';

  @override
  String get proposalCloseHint =>
      'Choose the option you decided on: the others get a notification.';

  @override
  String get proposalTie => 'It’s a tie: choose among the most voted.';

  @override
  String get proposalReopen => 'Reopen';

  @override
  String get proposalEdit => 'Edit';

  @override
  String get proposalDelete => 'Delete';

  @override
  String get proposalMoreActions => 'More actions';

  @override
  String proposalDeleted(String question) {
    return 'Proposal deleted: “$question”';
  }

  @override
  String proposalDecidedBy(String name) {
    return 'Decided by $name';
  }

  @override
  String get proposalDecided => 'Decided';

  @override
  String get proposalAddStop => 'Add as a stop';

  @override
  String get proposalStopInPlan => 'In the itinerary';

  @override
  String proposalStopAdded(String name, String day) {
    return '“$name” added to $day';
  }

  @override
  String get proposalPickDay => 'On which day?';

  @override
  String get proposalRemoveOption => 'Remove the option';

  @override
  String get proposalEditTitle => 'Edit the proposal';

  @override
  String get proposalQuestion => 'Question';

  @override
  String get proposalQuestionHint =>
      'E.g. Where do we have dinner on Saturday?';

  @override
  String get proposalDay => 'Day';

  @override
  String get proposalNoDay => 'None in particular';

  @override
  String get proposalDeadlineLabel => 'Voting until';

  @override
  String get proposalNoDeadline => 'No deadline';

  @override
  String get proposalMultipleLabel =>
      'People can vote for more than one option';

  @override
  String get proposalOptions => 'Options';

  @override
  String proposalOptionHint(int n) {
    return 'Option $n';
  }

  @override
  String get proposalPickPlace => 'Choose a place';

  @override
  String get proposalErrQuestion => 'Write the question.';

  @override
  String get proposalErrOptions => 'At least two options are needed.';

  @override
  String get proposalOptionText => 'Option';

  @override
  String get proposalOptionNote => 'Note (optional)';

  @override
  String proposalsBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proposals to vote on for this day',
      one: '1 proposal to vote on for this day',
    );
    return '$_temp0';
  }

  @override
  String get proposalsBannerAction => 'Vote';

  @override
  String notifProposalAdded(String actor, String subject) {
    return '$actor proposes: “$subject”';
  }

  @override
  String notifProposalClosed(String actor, String subject, String detail) {
    return '$actor closed “$subject”: $detail';
  }

  @override
  String offlineNewProposal(String question) {
    return 'New proposal “$question”';
  }

  @override
  String offlineEditProposal(String question) {
    return 'Edit of proposal “$question”';
  }

  @override
  String offlineDeleteProposal(String question) {
    return 'Deletion of proposal “$question”';
  }

  @override
  String offlineAddOption(String name) {
    return 'New option “$name”';
  }

  @override
  String offlineDeleteOption(String name) {
    return 'Deletion of option “$name”';
  }

  @override
  String offlineVote(String question) {
    return 'Vote on “$question”';
  }

  @override
  String offlineCloseProposal(String question) {
    return 'Closing of proposal “$question”';
  }

  @override
  String offlineReopenProposal(String question) {
    return 'Reopening of proposal “$question”';
  }

  @override
  String get linkCopy => 'Copy link';

  @override
  String get linkShare => 'Share';

  @override
  String get linkCopied => 'Link copied.';

  @override
  String get linkRegenerate => 'New link';

  @override
  String get linkRegenerateHint => 'The previous link will stop working.';

  @override
  String get linkRevoke => 'Revoke link';

  @override
  String get linkRevoked => 'Link revoked.';

  @override
  String reminderDayTitle(int minutes) {
    return 'Setting off in $minutes min';
  }

  @override
  String reminderDayBody(String day, String time) {
    return '$day: departure at $time';
  }

  @override
  String reminderDayBodyFrom(String day, String time, String place) {
    return '$day: departure at $time from $place';
  }

  @override
  String reminderStopTitle(int minutes, String stop) {
    return 'Leave for $stop in $minutes min';
  }

  @override
  String reminderStopBody(String time, String duration, String mode) {
    return 'Arrive at $time, $duration $mode';
  }

  @override
  String get channelGroupName => 'Group notifications';

  @override
  String get channelGroupDescription =>
      'Changes, expenses and proposals from your travel companions';

  @override
  String get channelRemindersName => 'Stop and journey reminders';

  @override
  String get channelRemindersDescription =>
      'Before setting off each day, before stops at a fixed time and on journeys';

  @override
  String get deviceSection => 'Phone notifications';

  @override
  String get deviceGroupTitle => 'Group notifications';

  @override
  String get deviceGroupBody =>
      'Changes, expenses and proposals from your travel companions, as soon as they happen, even with the app closed.';

  @override
  String get deviceSectionBrowser => 'Browser notifications';

  @override
  String get browserGroupBody =>
      'Changes, expenses and proposals from your travel companions, as soon as they happen, even with the tab closed (while the browser is open).';

  @override
  String get pushUnavailable =>
      'Not enabled on this server: notifications stay in the app’s list.';

  @override
  String get pushRefused =>
      'The browser doesn’t allow this site to show notifications: allow them in the site settings.';

  @override
  String get deviceRemindersTitle => 'Stop and journey reminders';

  @override
  String get deviceRemindersBody =>
      'Before setting off each day, before heading to stops at a fixed time and on journeys (when to leave, shuttle, boarding, check-in), over the next 7 days.';

  @override
  String get deviceLead => 'Notice';

  @override
  String deviceLeadMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get devicePermissionDenied =>
      'Android doesn’t allow the app to show notifications.';

  @override
  String get devicePermissionAllow => 'Allow';

  @override
  String get deviceExactDenied =>
      'Without the exact alarms permission, reminders may arrive a few minutes late.';

  @override
  String get deviceExactAllow => 'Exact times';

  @override
  String get tripSectionToday => 'Today';

  @override
  String get tripsInProgress => 'In progress';

  @override
  String todayHeading(String date) {
    return 'Today, $date';
  }

  @override
  String get todayNotInProgressTitle => 'The trip isn’t under way';

  @override
  String get todayNotInProgressBody => 'This view is for the days of the trip.';

  @override
  String get todayFreeTitle => 'Free day';

  @override
  String get todayFreeBody => 'There are no stops planned for today.';

  @override
  String get todayFinishedTitle => 'Today’s stops are done';

  @override
  String todayFinishedBody(String name) {
    return 'The last one was $name.';
  }

  @override
  String get todayYouAreAt => 'You’re here';

  @override
  String todayUntil(String time) {
    return 'until $time';
  }

  @override
  String get todayFirstStop => 'First stop';

  @override
  String get todayNextStop => 'Next stop';

  @override
  String todayLeaveAt(String time) {
    return 'Leave at $time';
  }

  @override
  String todayArriveAt(String time) {
    return 'arrive at $time';
  }

  @override
  String todayLeaveIn(String duration) {
    return 'in $duration';
  }

  @override
  String get todayLeaveNowHint => 'time to go';

  @override
  String todayLeaveLate(String duration) {
    return 'already $duration late';
  }

  @override
  String get todayNavigate => 'Navigate';

  @override
  String get todayLeavingNow => 'We’re leaving now';

  @override
  String get todayLate => 'We’re running late';

  @override
  String todayLateBy(int minutes) {
    return '+$minutes min';
  }

  @override
  String get todayLateOther => 'Other…';

  @override
  String get todayLateDialogTitle => 'How late are you?';

  @override
  String get todayLateDialogLabel => 'Minutes late';

  @override
  String get todayOnTime => 'We’re on time';

  @override
  String get todayDelayUpdated => 'Times updated for the whole group.';

  @override
  String get todayRest => 'The day';

  @override
  String get todayOpenPlan => 'Itinerary';

  @override
  String todayBackAt(String place, String time) {
    return 'Back at $place at $time';
  }

  @override
  String delayLate(String duration) {
    return 'Running $duration late';
  }

  @override
  String delayEarly(String duration) {
    return 'Running $duration early';
  }

  @override
  String delayHint(String stop) {
    return 'Times moved for the whole group from $stop on.';
  }

  @override
  String get navigateFailed => 'There’s no app for directions.';

  @override
  String offlineDelaySet(String duration) {
    return '$duration delay';
  }

  @override
  String get offlineDelayCleared => 'On time';

  @override
  String get historyTitle => 'History';

  @override
  String get historyAll => 'Changes';

  @override
  String get historyDeletedStops => 'Deleted stops';

  @override
  String get historyYou => 'You';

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
      'No changes yet: here you see who changes the trip, what and when.';

  @override
  String get historyDeletedIntro =>
      'A deleted stop can be restored for 30 days, with its ratings, expenses, documents and photos.';

  @override
  String get historyDeletedEmpty => 'No stops deleted in the last 30 days.';

  @override
  String get historyRestore => 'Restore';

  @override
  String get historyRestoreWhere => 'On which day?';

  @override
  String get historyRestoreOffline =>
      'You need a connection to restore a stop.';

  @override
  String get historyDayGone => 'Its day no longer exists';

  @override
  String historyDeletedBy(String who, String when) {
    return 'Deleted by $who, $when';
  }

  @override
  String historyDeletedByYou(String when) {
    return 'Deleted by you, $when';
  }

  @override
  String historyDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Can be restored for $days more days',
      one: 'Can be restored for one more day',
    );
    return '$_temp0';
  }

  @override
  String stopRestored(String name) {
    return '“$name” is back in the plan.';
  }

  @override
  String get commonUndo => 'Undo';

  @override
  String get historyTrip => 'Trip details changed';

  @override
  String get historyJourneyDefaults => 'Journey margins changed';

  @override
  String get historyOther => 'Trip changed';

  @override
  String historyMember(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Person added',
      'deleted': 'Person removed',
      'left': 'Left the trip',
      'other': 'Role changed',
    });
    return '$_temp0';
  }

  @override
  String historyProposal(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Proposal added',
      'deleted': 'Proposal deleted',
      'other': 'Proposal changed',
    });
    return '$_temp0';
  }

  @override
  String historyDay(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'reordered': 'Stops reordered',
      'swapped': 'Days swapped',
      'other': 'Day changed',
    });
    return '$_temp0';
  }

  @override
  String historyStop(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Stop added',
      'deleted': 'Stop deleted',
      'restored': 'Stop restored',
      'moved': 'Stop moved to another day',
      'other': 'Stop changed',
    });
    return '$_temp0';
  }

  @override
  String historyLodging(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Accommodation added',
      'deleted': 'Accommodation deleted',
      'other': 'Accommodation changed',
    });
    return '$_temp0';
  }

  @override
  String historyJourney(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Journey added',
      'deleted': 'Journey deleted',
      'other': 'Journey changed',
    });
    return '$_temp0';
  }

  @override
  String historyExpense(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Expense added',
      'deleted': 'Expense deleted',
      'other': 'Expense changed',
    });
    return '$_temp0';
  }

  @override
  String historyAttachment(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Document added',
      'deleted': 'Document deleted',
      'other': 'Document changed',
    });
    return '$_temp0';
  }

  @override
  String historyChecklist(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'List item added',
      'deleted': 'List item removed',
      'other': 'List item changed',
    });
    return '$_temp0';
  }

  @override
  String historyChecklistMany(int count, String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': '$count list items added',
      'other': '$count list items changed',
    });
    return '$_temp0';
  }

  @override
  String historyBudget(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'deleted': 'Planned budget removed',
      'other': 'Planned budget changed',
    });
    return '$_temp0';
  }

  @override
  String get tripMenuTransfers => 'Journeys';

  @override
  String get transfersIntro =>
      'Door-to-door journeys: from your stay (or home) to arrival, with taxis, flights, trains, cars and car parks. In the itinerary each journey sits among the stops of its day.';

  @override
  String get transfersNone => 'No journeys yet';

  @override
  String get transfersAdd => 'Add journey';

  @override
  String get transferNew => 'New journey';

  @override
  String get transferEdit => 'Edit journey';

  @override
  String get transferFrom => 'From';

  @override
  String get transferTo => 'To';

  @override
  String get transferPickPlace => 'Choose the place';

  @override
  String get transferPickPlaceHint => 'Station, airport, port…';

  @override
  String get transferWhereFrom => 'Where do you leave from?';

  @override
  String get transferWhereTo => 'Where do you arrive?';

  @override
  String get transferDepartureDay => 'Departure day';

  @override
  String get transferDepartureTime => 'Departure time';

  @override
  String get transferArrivalDay => 'Arrival day';

  @override
  String get transferArrivalTime => 'Arrival time';

  @override
  String get transferLocalTimes =>
      'Local times of each place, as on the ticket: the time zone comes from the location.';

  @override
  String get transferCarrier => 'Carrier';

  @override
  String get transferNumber => 'Number';

  @override
  String get transferBookingCode => 'Booking code';

  @override
  String get transferSeats => 'Seats';

  @override
  String get transferNotes => 'Notes';

  @override
  String get transferPassengers => 'Who travels';

  @override
  String get transferPlacesRequired =>
      'Choose where you leave from and where you arrive.';

  @override
  String transferRemoved(String name) {
    return '“$name” removed from journeys.';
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
  String get transferLocalTime => 'local times';

  @override
  String transferArrivesAt(String time) {
    return 'Arrives at $time';
  }

  @override
  String get transferDepartureLabel => 'Departure';

  @override
  String get transferArrivalLabel => 'Arrival';

  @override
  String transferBeThereBy(String time) {
    return 'Be there by $time';
  }

  @override
  String transferLate(String duration) {
    return 'You arrive $duration after the recommended time for the journey';
  }

  @override
  String transferBooking(String code) {
    return 'Booking $code';
  }

  @override
  String transferSeatsValue(String seats) {
    return 'Seats $seats';
  }

  @override
  String transferTravellers(String names) {
    return 'Travelling: $names';
  }

  @override
  String dayStartsAfterArrival(String time) {
    return 'Starts at $time, after arriving';
  }

  @override
  String get anchorTransfer => 'Journey arrival';

  @override
  String docLinkTransfer(String name) {
    return 'Leg: $name';
  }

  @override
  String offlineEditTransfer(String from, String to) {
    return 'Journey $from – $to edited';
  }

  @override
  String get todayTransfers => 'Today’s journeys';

  @override
  String todayTransferDirections(String place) {
    return 'Directions to $place';
  }

  @override
  String get placesImport => 'Import places';

  @override
  String get placesImportFromFile => 'Import from a file';

  @override
  String get placesImportOffline => 'You need a connection to import places.';

  @override
  String get placesImportReading => 'Reading the file…';

  @override
  String placesImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places in the file',
      one: '1 place in the file',
    );
    return '$_temp0';
  }

  @override
  String placesImportSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items skipped: no name or not points.',
      one: '1 item skipped: no name or not a point.',
    );
    return '$_temp0';
  }

  @override
  String get placesImportGeocodingUnavailable =>
      'Place search isn’t responding: places without a position can’t be imported right now.';

  @override
  String get placesImportGeocodingLimit =>
      'Only the first 50 places without a position were searched by name.';

  @override
  String get placesImportToCheckHint =>
      '\"To check\": position found by searching the name, verify it after importing.';

  @override
  String get placesImportStatusNew => 'New';

  @override
  String get placesImportStatusSaved => 'Already saved';

  @override
  String get placesImportStatusRepeated => 'Repeated in the file';

  @override
  String get placesImportStatusToCheck => 'To check';

  @override
  String get placesImportStatusNoLocation => 'No position';

  @override
  String get placesImportCollection => 'Collection';

  @override
  String get placesImportNewCollection => 'New collection';

  @override
  String get placesImportCollectionName => 'Name of the new collection';

  @override
  String get placesImportTags => 'Tags to add (comma separated)';

  @override
  String get placesImportGroupsHint => 'The file’s folders become tags.';

  @override
  String get placesImportAll => 'All';

  @override
  String get placesImportNone => 'None';

  @override
  String placesImportButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Import $count places',
      one: 'Import 1 place',
      zero: 'Import',
    );
    return '$_temp0';
  }

  @override
  String placesImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places imported.',
      one: '1 place imported.',
    );
    return '$_temp0';
  }

  @override
  String get stopVisited => 'We were here';

  @override
  String get stopVisitedUndo => 'Unmark “we were here”';

  @override
  String get stopVisitedHint => 'The check mark is for the whole group.';

  @override
  String stopVisitedBy(String name, String when) {
    return 'Marked by $name, $when';
  }

  @override
  String get stopVisitedViewer =>
      'Trip editors mark the stops you have been to.';

  @override
  String get stopReviews => 'Ratings and comments';

  @override
  String get reviewYours => 'Your rating';

  @override
  String reviewStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stars',
      one: '1 star',
    );
    return '$_temp0';
  }

  @override
  String get reviewComment => 'A short comment (optional)';

  @override
  String get reviewRemove => 'Remove rating';

  @override
  String get reviewGroup => 'Group ratings';

  @override
  String get reviewNone => 'Nobody has rated this stop yet.';

  @override
  String get reviewErrRating => 'Pick from 1 to 5 stars.';

  @override
  String get reviewSaved => 'Rating saved';

  @override
  String ratingSummary(String average, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ratings',
      one: '1 rating',
    );
    return '$average out of 5 · $_temp0';
  }

  @override
  String get diaryTitle => 'Diary';

  @override
  String get diaryWrite => 'Write in the diary';

  @override
  String get diaryEmpty => 'Nothing yet: how did it go?';

  @override
  String get diaryNew => 'New diary entry';

  @override
  String get diaryEdit => 'Edit entry';

  @override
  String get diaryText => 'How did it go?';

  @override
  String get diaryDelete => 'Delete entry';

  @override
  String get diaryDeleted => 'Diary entry deleted';

  @override
  String get diaryErrText => 'Write something.';

  @override
  String get diaryEdited => 'edited';

  @override
  String get diaryEntryActions => 'Entry actions';

  @override
  String placeVisitedIn(String when, String trip) {
    return 'You’ve been here: $when, $trip';
  }

  @override
  String placeVisitedMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: ' and $count more trips',
      one: ' and one more trip',
    );
    return '$_temp0';
  }

  @override
  String notifDiaryAdded(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'wrote $count diary entries',
      one: 'wrote in the diary',
    );
    return '$actor $_temp0';
  }

  @override
  String offlineVisitStop(String name) {
    return '“$name”: we were here';
  }

  @override
  String offlineUnvisitStop(String name) {
    return '“$name”: check mark removed';
  }

  @override
  String offlineReviewStop(String name) {
    return 'Rating for “$name”';
  }

  @override
  String offlineDeleteReview(String name) {
    return 'Rating removed from “$name”';
  }

  @override
  String get offlineNewDiaryEntry => 'New diary entry';

  @override
  String get offlineEditDiaryEntry => 'Diary entry edited';

  @override
  String get offlineDeleteDiaryEntry => 'Diary entry deleted';

  @override
  String get widgetSignedOut => 'Sign in to see your trips';

  @override
  String get widgetOpenApp => 'Tap to open the app';

  @override
  String get widgetNextTrip => 'Next trip';

  @override
  String get widgetTomorrow => 'tomorrow';

  @override
  String widgetInDays(int days) {
    return 'in $days days';
  }

  @override
  String get widgetNoTrips => 'No trips planned';

  @override
  String widgetThen(String name) {
    return 'Then $name';
  }

  @override
  String get widgetTimeDeparts => 'departs';

  @override
  String get widgetTimeUntil => 'until';

  @override
  String get widgetTimeLeave => 'leave';

  @override
  String get widgetTimeArrive => 'arrive';

  @override
  String get nearbyTitle => 'Nearby';

  @override
  String nearbyAround(String name) {
    return 'Around $name';
  }

  @override
  String nearbyAroundAt(String name, String date, String time) {
    return 'Around $name, $date at $time';
  }

  @override
  String get nearbyMyPosition => 'My location';

  @override
  String get nearbyMyPositionNow => 'Around you, right now';

  @override
  String get nearbyLocating => 'Finding your location…';

  @override
  String get nearbyLocationDenied =>
      'Without location permission you can only search around stops and stays.';

  @override
  String get nearbyLocationOff => 'Location is turned off on this device.';

  @override
  String get nearbyLocationFailed => 'Couldn’t find your location.';

  @override
  String get nearbyLocationNote =>
      'Your location is read once for this search: it is never saved or shared.';

  @override
  String get nearbyOnlyOpen => 'Open only';

  @override
  String get nearbyOffline =>
      'You’re offline: searching for nearby places needs a connection.';

  @override
  String nearbyNone(String distance) {
    return 'Nothing of this kind within $distance.';
  }

  @override
  String get nearbyNoneOpen =>
      'No place is known to be open: opening hours are known only for some places. Try without the filter.';

  @override
  String nearbyWalk(String distance, String minutes) {
    return '$distance · $minutes min walk';
  }

  @override
  String get nearbyOpen => 'Open';

  @override
  String nearbyOpenUntil(String time) {
    return 'Open until $time';
  }

  @override
  String nearbyOpensAt(String time) {
    return 'Opens at $time';
  }

  @override
  String get nearbyClosed => 'Closed';

  @override
  String get nearbyClosedToday => 'Closed all day';

  @override
  String get nearbyHoursUnknown => 'Hours unknown';

  @override
  String get nearbyAddStop => 'Add as stop';

  @override
  String nearbyAddStopAfter(String name) {
    return 'Add after “$name”';
  }

  @override
  String get nearbySave => 'Save to places';

  @override
  String nearbySaved(String name) {
    return '“$name” saved to your places.';
  }

  @override
  String nearbyStopAdded(String name) {
    return '“$name” added to the day.';
  }

  @override
  String get nearbyMore => 'More actions';

  @override
  String get nearbyCatRestaurants => 'Restaurants';

  @override
  String get nearbyCatCafes => 'Cafés and bars';

  @override
  String get nearbyCatIceCream => 'Ice cream';

  @override
  String get nearbyCatSupermarkets => 'Supermarkets';

  @override
  String get nearbyCatPharmacies => 'Pharmacies';

  @override
  String get nearbyCatToilets => 'Public toilets';

  @override
  String get nearbyCatAtms => 'Cash machines';

  @override
  String get nearbyCatTransit => 'Transit stops';

  @override
  String get nearbyCatParking => 'Parking';

  @override
  String get nearbyCatSights => 'Museums and sights';

  @override
  String get nearbyUnnamedToilet => 'Public toilet';

  @override
  String get nearbyUnnamedAtm => 'Cash machine';

  @override
  String get nearbyUnnamedParking => 'Car park';

  @override
  String get nearbyUnnamed => 'Unnamed';

  @override
  String weatherRainFrom(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rain from $time on $count outdoor stops',
      one: 'Rain from $time on the outdoor stop',
    );
    return '$_temp0';
  }

  @override
  String stopRain(int percent, String time) {
    return 'Rain $percent% from $time';
  }

  @override
  String get stopOutdoor => 'Outdoors';

  @override
  String get stopOutdoorHint =>
      'Used for rain alerts. Parks and viewpoints already are.';

  @override
  String get rainSheetTitle => 'Rain expected';

  @override
  String get rainSheetStops => 'Outdoor stops in the rain';

  @override
  String get rainSheetDryDays => 'Nearby days without rain';

  @override
  String get rainSheetNoDryDays =>
      'The forecast has no nearby days without rain. You can move single stops from their menu.';

  @override
  String rainSheetSource(String source) {
    return 'Hourly forecast for the visiting hours, from $source';
  }

  @override
  String get daySwap => 'Swap with another day';

  @override
  String get daySwapChoose => 'With which day?';

  @override
  String get daySwapTitle => 'Swap the days?';

  @override
  String daySwapBody(String from, String to) {
    return 'The plan of $from moves to $to and vice versa: stops, title, notes and start time. Stays, transfers, diary and expenses keep their date.';
  }

  @override
  String daySwapFixedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count stops have a fixed time (bookings?): check that they also work on the other day.',
      one: 'One stop has a fixed time (a booking?): check that it also works on the other day.',
    );
    return '$_temp0';
  }

  @override
  String get daySwapConfirm => 'Swap';

  @override
  String get daySwapDone => 'Days swapped';

  @override
  String get daySwapEmpty => 'Free day';

  @override
  String get notifRainToday => 'today';

  @override
  String get notifRainTomorrow => 'tomorrow';

  @override
  String notifRainExpected(String when, String time, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count outdoor stops',
      one: '1 outdoor stop',
    );
    return 'Rain expected $when from $time: $_temp0';
  }

  @override
  String get calendarFeedTitle => 'Calendar subscription';

  @override
  String get calendarFeedButton => 'Calendar subscription';

  @override
  String get calendarFeedAccountLabel => 'Calendar';

  @override
  String get calendarFeedExportHint =>
      'All your trips, updated automatically when the plan changes';

  @override
  String get calendarFeedIntro =>
      'A personal link to add once to the calendar on your phone or computer: your trips show up there and update automatically when the plan changes.';

  @override
  String get calendarFeedCreate => 'Create link';

  @override
  String get calendarFeedGoogle => 'Add to Google Calendar';

  @override
  String get calendarFeedOpen => 'Open in calendar';

  @override
  String get calendarFeedHowTitle => 'How to add it';

  @override
  String get calendarFeedHowGoogle =>
      'Google Calendar: on a computer, Other calendars > + > From URL, then paste the link. The Android app can’t add it, but the calendar then shows up there too. Google refreshes it every few hours.';

  @override
  String get calendarFeedHowApple =>
      'Apple Calendar: on a Mac File > New Calendar Subscription; on iPhone Settings > Calendar > Accounts > Add Account > Other > Add Subscribed Calendar.';

  @override
  String get calendarFeedHowOther =>
      'Outlook: Add calendar > Subscribe from web. Thunderbird: New Calendar > On the Network, iCalendar format.';

  @override
  String get calendarFeedPrivacy =>
      'Anyone with the link sees your trips without signing in: keep it to yourself and, if it ends up in the wrong hands, make a new link. It stops updating if your account is blocked or if you don’t sign in to the app for three months.';

  @override
  String get calendarFeedRegenerateConfirm =>
      'Make a new link? The previous one stops working: you’ll need to replace it in every calendar you added it to.';

  @override
  String get calendarFeedRevokeConfirm =>
      'Revoke the link? The calendars you added it to will stop updating.';

  @override
  String get calendarFeedOffline =>
      'Managing the calendar subscription needs a connection.';

  @override
  String get calendarFeedLoadFailed =>
      'Couldn’t load the calendar subscription.';

  @override
  String get templatesTitle => 'Template lists';

  @override
  String get templatesAccountLabel => 'Templates';

  @override
  String get templatesManageButton => 'Manage template lists';

  @override
  String get templatesUse => 'Use a template list';

  @override
  String get templatesSaveAs => 'Save as template list';

  @override
  String get templatesUseHint =>
      'Items already in the lists aren’t added again.';

  @override
  String get templatesEmpty =>
      'You have no template lists yet. From a trip’s lists choose “Save as template list”, or create a new one.';

  @override
  String get templatesIntro =>
      'To-do and packing lists to reuse: “City weekend”, “Mountains”, “Flight with hand luggage”… Only you can see them.';

  @override
  String templatesTodoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to-dos',
      one: '1 to-do',
    );
    return '$_temp0';
  }

  @override
  String templatesPackingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count packing items',
      one: '1 packing item',
    );
    return '$_temp0';
  }

  @override
  String get templatesAllPresent => 'all already in the lists';

  @override
  String templatesApplied(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count items from “$name”',
      one: 'Added 1 item from “$name”',
    );
    return '$_temp0';
  }

  @override
  String templatesNothingToAdd(String name) {
    return 'The items of “$name” are already all in the lists.';
  }

  @override
  String get templatesName => 'Name';

  @override
  String get templatesSaveLists => 'Lists to save';

  @override
  String get templatesSaveNote =>
      'Items are saved with their notes and “for everyone”. Due dates become days before departure; assignees and ticks stay in the trip.';

  @override
  String get templatesReplace => 'Replace';

  @override
  String get templatesReplaceHint =>
      'You already have a template list with this name: it will be replaced.';

  @override
  String templatesSaved(String name) {
    return 'Template list “$name” saved';
  }

  @override
  String get templatesNew => 'New template';

  @override
  String get templatesEdit => 'Edit template';

  @override
  String get templatesDelete => 'Delete template list';

  @override
  String templatesDeleteConfirm(String name) {
    return 'Delete the template list “$name”? Trips where you used it don’t change.';
  }

  @override
  String templatesDeleted(String name) {
    return 'Template list “$name” deleted';
  }

  @override
  String get templatesAddItem => 'Add an item';

  @override
  String get templatesNoItems => 'No items';

  @override
  String get templatesDueDays => 'Due: days before departure';

  @override
  String get templatesDueDaysHint =>
      'Empty: no due date. 0: departure day. Negative: during the trip.';

  @override
  String templatesDueBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Due $days days before departure',
      one: 'Due 1 day before departure',
      zero: 'Due on departure day',
    );
    return '$_temp0';
  }

  @override
  String templatesDueAfter(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Due $days days after departure',
      one: 'Due 1 day after departure',
    );
    return '$_temp0';
  }

  @override
  String get templatesErrName => 'Write the name of the template list.';

  @override
  String get templatesErrItems => 'Add at least one item.';

  @override
  String get templatesErrLists => 'Choose at least one list with items.';

  @override
  String get templatesErrDays => 'Enter a number of days from -60 to 365.';

  @override
  String get templatesLoadFailed => 'The template lists couldn’t be loaded.';

  @override
  String offlineAddChecklistItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items from a template list',
      one: '1 item from a template list',
      zero: 'Template list (no new items)',
    );
    return '$_temp0';
  }

  @override
  String get statusTitle => 'System status';

  @override
  String get statusRecheck => 'Check again';

  @override
  String get statusAllGood => 'Everything works';

  @override
  String get statusUnavailable => 'System status not available';

  @override
  String get statusUsersCardHint =>
      'Services, disk space, backups and scheduled jobs';

  @override
  String get statusYes => 'Yes';

  @override
  String get statusNo => 'No';

  @override
  String statusProblems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count problems',
      one: '1 problem',
    );
    return '$_temp0';
  }

  @override
  String statusWarnings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count warnings',
      one: '1 warning',
    );
    return '$_temp0';
  }

  @override
  String statusCheckedAt(String time) {
    return 'Checked at $time';
  }

  @override
  String statusLatency(int ms) {
    return '$ms ms';
  }

  @override
  String statusGroup(String group) {
    String _temp0 = intl.Intl.selectLogic(group, {
      'server': 'Server',
      'access': 'Sign-in',
      'services': 'Services',
      'jobs': 'Scheduled jobs',
      'other': '$group',
    });
    return '$_temp0';
  }

  @override
  String statusItem(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'api': 'Travel Planner API',
      'database': 'Database',
      'storage': 'File storage',
      'databaseBackup': 'Database backup',
      'backup': 'Attachments backup',
      'accessBackup': 'Sign-in backup',
      'authelia': 'Authelia (sign-in)',
      'lldap': 'lldap (users and groups)',
      'users': 'Accounts',
      'valhalla': 'Routes (Valhalla)',
      'otp': 'Public transport (OpenTripPlanner)',
      'photon': 'Place search (Photon)',
      'photonFallback': 'Fallback search (Photon)',
      'overpass': 'Nearby (Overpass)',
      'weather': 'Weather (Open-Meteo)',
      'exchangeRates': 'Exchange rates (ECB)',
      'immich': 'Photos (Immich)',
      'rainJob': 'Rain alerts',
      'folderJob': 'Trip folders and photos',
      'ratesJob': 'Exchange rate downloads',
      'debtJob': 'Balance reminders',
      'cleanupJob': 'Old data cleanup',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String statusState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'working': 'Working',
      'disabled': 'Turned off',
      'notConfigured': 'Not configured',
      'unreachable': 'Unreachable',
      'timeout': 'No answer in time',
      'httpError': 'Answers with an error',
      'slow': 'Answers slowly',
      'issuerMismatch': 'The issuer does not match the configured address: sign-in does not work',
      'linkOnly': 'Not checked: only the link to its page is known',
      'pendingMigrations': 'Database updates pending',
      'diskLow': 'Almost out of space',
      'diskCritical': 'Out of space or nearly: uploads may fail',
      'spaceUnknown': 'Free space cannot be read',
      'backupOld': 'The last backup is old',
      'backupMissing': 'No backup found',
      'backupFailed': 'The last backup failed',
      'integrityFailed': 'The database integrity check found errors',
      'integrityOld': 'The last integrity check is old',
      'notRunYet': 'Not run yet since the start',
      'jobLate': 'Stuck: it has not run for too long',
      'jobFailed': 'The last run had errors',
      'other': 'Unknown state',
    });
    return '$_temp0';
  }

  @override
  String statusFact(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'version': 'Version',
      'commit': 'Commit',
      'environment': 'Environment',
      'startedAt': 'Started',
      'runtime': 'Runtime',
      'memory': 'Memory in use',
      'postgres': 'PostgreSQL',
      'postgis': 'PostGIS',
      'databaseSize': 'Size',
      'lastMigration': 'Last migration',
      'pendingMigrations': 'Pending migrations',
      'free': 'Free space',
      'total': 'Total space',
      'files': 'Trip files',
      'filesSize': 'Space used by files',
      'lastBackup': 'Last backup',
      'backupSize': 'Size of the last one',
      'backups': 'Backups kept',
      'lastCheck': 'Last integrity check',
      'url': 'Address',
      'accounts': 'Accounts',
      'blocked': 'Blocked',
      'recentLogins': 'Signed in during the last 30 days',
      'sessions': 'Open sessions',
      'rainAlerts': 'Rain alerts',
      'lastRates': 'Latest rates',
      'serviceUser': 'Service user',
      'serviceUserAdmin': 'Service user is an administrator',
      'interval': 'Interval',
      'lastRun': 'Last run',
      'lastSuccess': 'Last successful run',
      'alertsSent': 'Alerts sent in the last run',
      'tripsChecked': 'Trips checked',
      'ratesDays': 'Days of rates downloaded',
      'failures': 'Failed',
      'queue': 'Trips waiting',
      'remindersSent': 'Reminders sent in the last run',
      'rowsDeleted': 'Rows deleted in the last run',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String get accountDataLabel => 'Your data';

  @override
  String get accountExportButton => 'Export my data';

  @override
  String get accountExportTitle => 'Export my data';

  @override
  String get accountExportBody =>
      'A ZIP archive with your profile, saved places, template lists, notifications and the trips you take part in (days, stops, expenses, lists, diary), as readable JSON files. It also contains the receipts, documents and original photos you uploaded. With many photos the archive is large and the download can take a few minutes.';

  @override
  String get accountExportDownload => 'Download';

  @override
  String get accountDeleteButton => 'Delete account';

  @override
  String get accountDeleteTitle => 'Delete the account?';

  @override
  String accountDeleteTitleOf(String name) {
    return 'Delete $name’s account?';
  }

  @override
  String get accountDeleteIntroSelf =>
      'Deletion cannot be undone. If you need them, export your data first.';

  @override
  String accountDeleteIntroAdmin(String name, String email) {
    return 'Account $email. Deletion cannot be undone: if needed, $name can first export their data from the Account page.';
  }

  @override
  String get accountDeleteTripsDeleted =>
      'Trips deleted (there are no other participants)';

  @override
  String get accountDeleteTripsHandOver => 'Trips handed over to another owner';

  @override
  String accountDeleteNewOwner(String name) {
    return 'to $name';
  }

  @override
  String get accountDeleteTripsLeft => 'Shared trips to leave';

  @override
  String get accountDeleteSharedData =>
      'In shared trips expenses, documents, lists and proposals stay with the group, under the name “Deleted account”. Diary entries and stop ratings are deleted.';

  @override
  String get accountDeleteBalances =>
      'Balances still open: better settle them first, afterwards only the others can mark them as paid';

  @override
  String accountDeletePhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'the $count photos',
      one: 'the photo',
    );
    return 'Also delete $_temp0 uploaded to shared trips';
  }

  @override
  String get accountDeletePhotosKept =>
      'If you don’t delete them they stay in the trip album, without the uploader’s name.';

  @override
  String get accountDeletePhotosTrash =>
      'They go to the Immich trash, which empties itself after a few days.';

  @override
  String get accountDeleteAlsoTitle => 'Also deleted';

  @override
  String accountDeleteAlso(int places) {
    String _temp0 = intl.Intl.pluralLogic(
      places,
      locale: localeName,
      other: 'The $places saved places, template lists',
      one: 'The saved place, template lists',
      zero: 'Template lists',
    );
    return '$_temp0, notifications and the sessions open on every device.';
  }

  @override
  String get accountDeleteLldapSelf =>
      'The Authelia user is not deleted: signing in again you would find an empty account. To remove access too, ask the administrator.';

  @override
  String accountDeleteLldapAdmin(String group) {
    return 'The user stays in lldap: to remove access too, take them out of the $group group (Manage users), otherwise signing in again they will find an empty account.';
  }

  @override
  String get accountDeleteLldapBlocked =>
      'The account is blocked and stays blocked: the same Authelia user will no longer be able to sign in, not even with a new account. To let the person back in, a new lldap user is needed.';

  @override
  String accountDeleteConfirm(String name) {
    return 'To confirm, type “$name”';
  }

  @override
  String get accountDeleteOffline => 'Deleting the account needs a connection.';

  @override
  String accountDeleted(String name) {
    return '$name’s account deleted.';
  }

  @override
  String get accountDeletedName => 'Deleted account';

  @override
  String get debtRemindersTitle => 'Balance reminders';

  @override
  String get debtRemindersHint => 'Until your balance is settled';

  @override
  String get debtRemindersOff => 'Never';

  @override
  String debtRemindersEvery(int days) {
    return 'Every $days days';
  }

  @override
  String get offlineEditDebtReminders => 'Balance reminders';

  @override
  String notifDebtYouOwe(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'you owe $amount to $count people',
      one: 'you owe $name $amount',
    );
    return 'Still to settle: $_temp0';
  }

  @override
  String notifDebtOwedToYou(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people owe you $amount',
      one: '$name owes you $amount',
    );
    return 'Still to settle: $_temp0';
  }

  @override
  String get legKindFlight => 'Flight';

  @override
  String get legKindTrain => 'Train';

  @override
  String get legKindBus => 'Bus';

  @override
  String get legKindFerry => 'Ferry';

  @override
  String get legKindWalk => 'On foot';

  @override
  String get legKindCar => 'Car';

  @override
  String get legKindTaxi => 'Taxi';

  @override
  String get legKindTransit => 'Public transport';

  @override
  String get legKindBike => 'Bike';

  @override
  String get legKindLift => 'Someone drives us';

  @override
  String get legKindParkingDrop => 'Leave the car at the car park';

  @override
  String get legKindParkingPickup => 'Pick up the car';

  @override
  String get legKindRentalPickup => 'Rental car pick-up';

  @override
  String get legKindRentalReturn => 'Rental car return';

  @override
  String get legKindSecurity => 'Security check';

  @override
  String get legKindBaggageClaim => 'Baggage claim';

  @override
  String get legKindOther => 'Other stop';

  @override
  String get legFamilyTicketed => 'Ticket';

  @override
  String get legFamilyFree => 'Free';

  @override
  String get legFamilyStop => 'Stop';

  @override
  String get journeyHome => 'Home';

  @override
  String get journeyHomeMine => 'Your home';

  @override
  String journeyHomeOf(String name) {
    return '$name’s home';
  }

  @override
  String get journeyUntitled => 'Journey';

  @override
  String get journeyYou => 'You';

  @override
  String journeyFromHome(String name, String time) {
    return '$name leaves home at $time';
  }

  @override
  String journeyYouFromHome(String time) {
    return 'You leave home at $time';
  }

  @override
  String journeyLeaveAt(String time) {
    return 'Leave at $time';
  }

  @override
  String journeyMeeting(String time) {
    return 'Meet at $time';
  }

  @override
  String get journeyMeetingHere => 'Meeting point';

  @override
  String get journeyMeetingTitle => 'Meeting point';

  @override
  String get journeyMeetingHint =>
      'Before the meeting point everyone has their own legs; the meeting point is the first shared leg.';

  @override
  String get journeyMeetingTime => 'Meeting time';

  @override
  String journeyMeetingAuto(String time) {
    return 'Empty = worked out ($time)';
  }

  @override
  String get journeyMeetingNote => 'Meeting point directions';

  @override
  String journeyStepsShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show the $count steps',
      one: 'Show the step',
    );
    return '$_temp0';
  }

  @override
  String get journeyStepsHide => 'Hide the steps';

  @override
  String get journeyBlockMenu => 'Journey actions';

  @override
  String get journeyEdit => 'Edit the journey';

  @override
  String get journeyDefaultPosition => 'Put back in the default place';

  @override
  String journeyLegCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count legs',
      one: '1 leg',
      zero: 'No legs',
    );
    return '$_temp0';
  }

  @override
  String get journeyHasWarnings => 'Times to check';

  @override
  String get journeyTitleField => 'Title (optional)';

  @override
  String get journeyDateField => 'Day';

  @override
  String get journeyDateHint =>
      'Needed without tickets or a fixed departure time: you leave when the stops before are over.';

  @override
  String get journeyLegsTitle => 'Legs';

  @override
  String get journeyLegsNone =>
      'Add the first leg: a flight, a train, a taxi, the car to the car park…';

  @override
  String get journeyAddFirstLeg => 'Add the first leg';

  @override
  String get journeyAddLeg => 'Add leg';

  @override
  String get journeyAddBefore => 'Add before';

  @override
  String get journeyAddAfter => 'Add after';

  @override
  String get journeyLegMenu => 'Leg actions';

  @override
  String get journeyLegNew => 'New leg';

  @override
  String get journeyLegEdit => 'Edit leg';

  @override
  String get journeyLegDelete => 'Delete leg';

  @override
  String get journeyDelete => 'Delete journey';

  @override
  String journeyDeleteConfirm(String name) {
    return 'Delete “$name” with all its legs? Linked documents stay, without the link.';
  }

  @override
  String get journeyDefaults => 'Margins';

  @override
  String get journeyDefaultsTitle => 'Journey margins';

  @override
  String get journeyDefaultsIntro =>
      'They apply to every leg of the trip without its own. A flight over 3,500 km is long-haul.';

  @override
  String get journeyDefaultsReset => 'Default values';

  @override
  String get defaultsFlightAdvance => 'At the airport before a flight';

  @override
  String get defaultsLongHaulAdvance => 'Before a long-haul flight';

  @override
  String get defaultsTrainAdvance => 'At the station before a train or bus';

  @override
  String get defaultsFerryAdvance => 'At the port before a ferry';

  @override
  String get defaultsFlightExit => 'To get out of the airport';

  @override
  String get defaultsBaggageExit => 'Extra with checked baggage';

  @override
  String get defaultsFerryExit => 'To get off the ferry';

  @override
  String get defaultsShuttle => 'Car park shuttle';

  @override
  String get defaultsFlightConnection => 'Minimum connection between flights';

  @override
  String get defaultsTrainConnection => 'Minimum connection between trains';

  @override
  String get minutesShort => 'min';

  @override
  String get legStopPlace => 'Where';

  @override
  String get legPlaceRequired => 'Choose where the stop is.';

  @override
  String get legTimesRequired =>
      'Enter the departure and arrival times of the ticket.';

  @override
  String get legTerminal => 'Terminal';

  @override
  String legTerminalValue(String terminal) {
    return 'Terminal $terminal';
  }

  @override
  String get legCheckedBaggage => 'Checked baggage';

  @override
  String get legMargins => 'Margins for this leg';

  @override
  String legMarginsHint(int advance, int exit) {
    return 'Empty = the trip ones: $advance min before, $exit min to get out';
  }

  @override
  String get legMarginsHintNew => 'Empty = the trip ones';

  @override
  String get legAdvance => 'Before departure';

  @override
  String get legExit => 'To get out';

  @override
  String get legMinConnection => 'Minimum connection';

  @override
  String get legDelay => 'Delay';

  @override
  String get legDelayHint => 'Announced: moves departure and arrival';

  @override
  String get legDurationManual => 'Duration';

  @override
  String get legDurationManualHint => 'Empty = worked out from the route';

  @override
  String get legDurationStop => 'Duration';

  @override
  String get legDurationStopHint => 'Empty = the typical duration of the stop';

  @override
  String get legFixedDeparture => 'Leave at a fixed time';

  @override
  String get legFixedDepartureHint =>
      'Without it, you leave as late as possible before a ticket or as soon as possible after one.';

  @override
  String get legDriver => 'Driver';

  @override
  String get legDriverNone => 'Not set';

  @override
  String legDriverValue(String name) {
    return '$name drives';
  }

  @override
  String get legDriverYou => 'you drive';

  @override
  String get legShuttle => 'With shuttle';

  @override
  String get legShuttleMinutes => 'Shuttle';

  @override
  String legShuttleMinutesHint(int minutes) {
    return 'Empty = $minutes min (trip margins)';
  }

  @override
  String get legOperator => 'Operator';

  @override
  String get legPassengersHint =>
      'Nobody selected = everyone. Before the meeting point everyone can have their own legs.';

  @override
  String get legTooFarWalk => 'Too far to walk: change mode or add a journey';

  @override
  String get legTooFarBike => 'Too far to cycle: change mode or add a journey';

  @override
  String dayTooFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count legs too long for their mode',
      one: '1 leg too long for its mode',
    );
    return '$_temp0';
  }

  @override
  String get legEstimated => 'estimated duration';

  @override
  String legLate(String duration) {
    return 'Arriving $duration after the recommended time';
  }

  @override
  String legShortConnection(String duration) {
    return 'Only $duration to connect';
  }

  @override
  String get homeLabel => 'Home';

  @override
  String get homeNone => 'Not set';

  @override
  String get homeSet => 'Set';

  @override
  String get homeChange => 'Change';

  @override
  String get homeClear => 'Remove';

  @override
  String get homeHint =>
      'Where you leave from for the first journey of a trip. Only you see where: the others see “leaves home”.';

  @override
  String get homePick => 'Where do you live?';

  @override
  String get homePickHint => 'Address or a nearby place: only you see it.';

  @override
  String reminderJourneyTitle(int minutes, String name) {
    return 'Leaving in $minutes min: $name';
  }

  @override
  String reminderJourneyBody(String time, String place, String leg) {
    return 'Leave at $time from $place ($leg)';
  }

  @override
  String reminderJourneyBodyShort(String time) {
    return 'Leave at $time';
  }

  @override
  String offlineEditJourney(String name) {
    return 'Journey “$name” edited';
  }

  @override
  String get notifJourneyOnTimeAny => 'Back on time';

  @override
  String notifJourneyOnTime(String leg) {
    return '$leg back on time';
  }

  @override
  String notifJourneyLateAny(String duration) {
    return 'Delay of $duration';
  }

  @override
  String notifJourneyLate(String leg, String duration) {
    return '$leg delayed by $duration';
  }

  @override
  String notifJourneyEarlyAny(String duration) {
    return 'Early by $duration';
  }

  @override
  String notifJourneyEarly(String leg, String duration) {
    return '$leg early by $duration';
  }

  @override
  String notifJourneyArrival(String what, String time) {
    return '$what: arriving at $time';
  }

  @override
  String notifJourneyArrivalAt(String what, String place, String time) {
    return '$what: arriving at $place at $time';
  }

  @override
  String parkedLevel(String level) {
    return 'Level $level';
  }

  @override
  String parkedSpot(String spot) {
    return 'Space $spot';
  }

  @override
  String parkedTicket(String ticket) {
    return 'Ticket $ticket';
  }

  @override
  String parkedCarAt(String place) {
    return 'Car left at $place';
  }

  @override
  String rentalPickedUpAt(String place) {
    return 'Car picked up at $place';
  }

  @override
  String parkedCarValue(String where) {
    return 'Car: $where';
  }

  @override
  String get parkedCarUnknown => 'Nobody noted where the car was left.';

  @override
  String get parkedCarAddPhoto => 'Photo of the car';

  @override
  String get parkedCarPhotoQueued =>
      'Photo added: it uploads as soon as there is a connection.';

  @override
  String get parkedCarTitle => 'Where I left the car';

  @override
  String get parkedCarHint =>
      'Note it when you leave it: on the way back you will find it in the pick-up stop.';

  @override
  String get parkedLevelField => 'Level';

  @override
  String get parkedSpotField => 'Row or space';

  @override
  String get parkedTicketField => 'Ticket number';

  @override
  String get parkedNoteField => 'Directions';

  @override
  String get parkedNoteHint => 'E.g. next to the blue lift';

  @override
  String get parkedCarPhotoLater =>
      'Once the stop is saved you can add photos of the car.';

  @override
  String get legRate => 'Rate';

  @override
  String get legRateHint => 'As text, e.g. €12 a day';

  @override
  String legRateValue(String rate) {
    return 'Rate $rate';
  }

  @override
  String get legOpeningHours => 'Opening hours';

  @override
  String get legOpeningHoursHint => 'E.g. 6am–midnight, keys at the desk';

  @override
  String legOpeningHoursValue(String hours) {
    return 'Opening hours: $hours';
  }

  @override
  String get legPairedParking => 'Where you left it';

  @override
  String get legPairedRental => 'Where you picked it up';

  @override
  String get legPairedNone => 'None';

  @override
  String get legPairedNoneParking =>
      'The trip has no stop yet where the car is left.';

  @override
  String get legPairedNoneRental => 'The trip has no rental car pick-up yet.';

  @override
  String get legNeedsTimes => 'Times to be added';

  @override
  String get legNeedsTimesHint =>
      'Ticket to complete: enter the departure and arrival day and time.';

  @override
  String legDelayed(String duration) {
    return 'Delayed by $duration';
  }

  @override
  String legEarly(String duration) {
    return 'Early by $duration';
  }

  @override
  String legDelayTitle(String leg) {
    return 'Delay: $leg';
  }

  @override
  String get legDelayIntro =>
      'The rest of the journey moves and whoever takes the leg gets a notice with the arrival time.';

  @override
  String get legDelayOnTime => 'On time';

  @override
  String get legDelayAction => 'Report a delay';

  @override
  String get legDelaySaved =>
      'Delay reported: whoever takes the leg gets a notice.';

  @override
  String get legAddExpense => 'Add as expense';

  @override
  String legExpenseValue(String amount) {
    return 'Expense added: $amount';
  }

  @override
  String expenseFromLeg(String leg) {
    return 'From the leg: $leg';
  }

  @override
  String get journeyReverse => 'Create the return';

  @override
  String get journeyReverseIntro =>
      'The legs are reversed: tickets still need times, number and booking.';

  @override
  String get journeyReverseIntroTicket =>
      'The legs are reversed. You can already enter the ticket’s times and number; booking and seats are added later.';

  @override
  String get journeyReverseCreatedTimed =>
      'Return created with the ticket times.';

  @override
  String get journeyReverseCreate => 'Create';

  @override
  String get journeyReverseCreated =>
      'Return created: complete the tickets with times and number.';

  @override
  String get journeyQuickStart => 'How are you getting there?';

  @override
  String get journeyQuickStartHint =>
      'A template or three questions prepare the legs; then you add times and details.';

  @override
  String get journeyWizardOpen => 'Answer three questions';

  @override
  String get journeyLegsOneByOne => 'Or add the legs one by one.';

  @override
  String get templateCarParkingFlight => 'Car + parking + flight';

  @override
  String get templateTrainFlight => 'Train + flight';

  @override
  String get templateFlightShuttle => 'Flight + shuttle';

  @override
  String get wizardTitle => 'New journey';

  @override
  String wizardStep(int step, int total) {
    return 'Question $step of $total';
  }

  @override
  String get wizardBack => 'Back';

  @override
  String get wizardNext => 'Next';

  @override
  String get wizardCreate => 'Create the journey';

  @override
  String get wizardMainQuestion => 'How do you travel?';

  @override
  String get wizardTicketTimes => 'Ticket times, if you already know them';

  @override
  String get wizardTimesLater =>
      'Local times, as on the ticket. If you don’t know them yet, leave them empty: you can add them later in the leg, with booking and seats.';

  @override
  String wizardApproachQuestion(String place) {
    return 'How do you get to $place?';
  }

  @override
  String wizardOnwardQuestion(String place) {
    return 'From $place, how do you continue?';
  }

  @override
  String get wizardOrigin => 'Where you leave from';

  @override
  String get wizardDestination => 'Where you are going';

  @override
  String get wizardAirportFrom => 'Departure airport';

  @override
  String get wizardAirportTo => 'Arrival airport';

  @override
  String get wizardStationFrom => 'Departure station';

  @override
  String get wizardStationTo => 'Arrival station';

  @override
  String get wizardPortFrom => 'Departure port';

  @override
  String get wizardPortTo => 'Arrival port';

  @override
  String get wizardCarParking => 'Car and parking';

  @override
  String get wizardAlreadyThere => 'I’m already there';

  @override
  String get wizardShuttle => 'Shuttle';

  @override
  String get wizardRental => 'Rental car';

  @override
  String get wizardPickedUp => 'Someone picks me up';

  @override
  String get wizardNothingAfter => 'Nothing';

  @override
  String get wizardParkingHint =>
      'The car park goes at the departure, with a shuttle: place, rate and space can be changed in the stop.';

  @override
  String get wizardOriginRequired => 'Enter where you leave from.';

  @override
  String get wizardDestinationRequired => 'Enter where you are going.';

  @override
  String offlineStepDone(String step) {
    return 'Step done: $step';
  }

  @override
  String offlineStepUndone(String step) {
    return 'Step to do: $step';
  }

  @override
  String get docKindIdCard => 'Identity card';

  @override
  String get docKindPassport => 'Passport';

  @override
  String get docKindVisa => 'Visa';

  @override
  String get docKindTravelAuthorization =>
      'Travel authorisation (ESTA, eTA...)';

  @override
  String get docKindDrivingLicence => 'Driving licence';

  @override
  String docNeedsPassport(String place) {
    return 'You need a passport for $place, valid until the end of the trip.';
  }

  @override
  String docExpired(String kind, String country, String date) {
    return '$kind ($country) expired on $date.';
  }

  @override
  String docExpiresDuring(String kind, String country, String date) {
    return '$kind ($country) expires on $date, before the end of the trip.';
  }

  @override
  String get docsLabel => 'Documents';

  @override
  String get docsNone => 'No documents';

  @override
  String docExpiresOn(String date) {
    return 'expires $date';
  }

  @override
  String get docsHint =>
      'Type, country and expiry of your documents: only you see them, for the notices in your trips.';

  @override
  String get docsAdd => 'Add document';

  @override
  String get docsEdit => 'Edit document';

  @override
  String get docsKind => 'Type';

  @override
  String get docsCountry => 'Country';

  @override
  String get docsExpires => 'Expiry date';

  @override
  String get docsNoNumbers =>
      'The document number is not needed and is not saved.';

  @override
  String get legBaggageAllowance => 'Baggage allowance';

  @override
  String get legBaggageAllowanceHint =>
      'E.g. 1 cabin bag 10 kg + 1 checked bag 23 kg';

  @override
  String get legCheckInHours => 'Online check-in from';

  @override
  String get legCheckInHoursHint => 'Hours before departure';

  @override
  String get hoursShort => 'h';

  @override
  String get legCheckInUrl => 'Check-in link';

  @override
  String get todayJourneyDone => 'All steps done';

  @override
  String todayStepsDone(int done, int total) {
    return '$done of $total steps done';
  }

  @override
  String meetingOnTheWay(String name) {
    return '$name: on the way';
  }

  @override
  String meetingArrived(String name, String time) {
    return '$name: at the meeting point since $time';
  }

  @override
  String get todayStepNavigate => 'Navigate';

  @override
  String get todayCheckIn => 'Online check-in';

  @override
  String get todayCheckInFailed => 'Can’t open the check-in.';

  @override
  String zoneShift(String shift) {
    return 'Time zone: $shift';
  }

  @override
  String get jetLagEast => 'jet lag: go to bed earlier and get morning light';

  @override
  String get jetLagWest => 'jet lag: afternoon light, stay up until evening';

  @override
  String reminderShuttleTitle(int minutes) {
    return 'Shuttle in $minutes min';
  }

  @override
  String reminderShuttleBody(String time, String place) {
    return 'The shuttle to the terminal leaves at $time from $place';
  }

  @override
  String reminderBoardingTitle(String leg) {
    return 'Boarding soon: $leg';
  }

  @override
  String reminderBoardingBody(String boarding, String departure) {
    return 'Boarding around $boarding, departure at $departure';
  }

  @override
  String reminderCheckInTitle(String leg) {
    return 'Online check-in open: $leg';
  }

  @override
  String reminderCheckInBody(String date, String time) {
    return 'Departure $date at $time';
  }

  @override
  String get packingAllowances => 'Baggage allowance';

  @override
  String get packingLiquidsWord => 'liquids';

  @override
  String get packingLiquids => 'Liquids in a clear bag (max 100 ml each)';

  @override
  String get packingLiquidsAdd => 'With a flight: add liquids in a bag';

  @override
  String get serverTitle => 'Your server';

  @override
  String get serverHint =>
      'Travel Planner works with your group’s server. Enter its address: whoever runs it can give it to you.';

  @override
  String get serverLabel => 'Server address';

  @override
  String get serverContinue => 'Continue';

  @override
  String get serverChange => 'Change';

  @override
  String get serverChangeTitle => 'Change server';

  @override
  String get serverChangeHint =>
      'You’ll be signed out and the app will restart. Trips and maps saved on this phone are deleted; those on the server stay.';

  @override
  String serverCurrent(String server) {
    return 'Server: $server';
  }

  @override
  String get accountServer => 'Server';

  @override
  String get serverErrorInvalid =>
      'This doesn’t look like an address. Write it like trips.example.com.';

  @override
  String get serverErrorInsecure =>
      'An https:// address is required: with http:// your sign-in and trips would travel unencrypted over the Internet.';

  @override
  String get serverErrorUnreachable =>
      'The server isn’t responding. Check the address and your connection.';

  @override
  String get serverErrorCertificate =>
      'This server’s certificate isn’t valid. Let whoever runs it know.';

  @override
  String get serverErrorOther =>
      'There’s no Travel Planner server at this address.';

  @override
  String get serverErrorSave => 'The address couldn’t be saved. Try again.';

  @override
  String get serverPendingTitle =>
      'Change server without sending your changes?';

  @override
  String serverPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'There are $count changes made offline that haven’t been sent: changing server will lose them. Go back online to send them.',
      one: 'There’s one change made offline that hasn’t been sent: changing server will lose it. Go back online to send it.',
    );
    return '$_temp0';
  }

  @override
  String get serverChangeAnyway => 'Change anyway';

  @override
  String get serverOldUnreachableTitle => 'The current server isn’t responding';

  @override
  String serverOldUnreachable(String server) {
    return 'You can change anyway. The phone forgets your access to $server right away; on the server the session stays open until it expires on its own.';
  }

  @override
  String get serverRestart =>
      'To finish changing server, close the app and open it again.';

  @override
  String get loginSessionExpired =>
      'Your session has expired: sign in again to continue.';

  @override
  String loginSessionExpiredWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count changes not sent yet are kept on this device: they will be sent',
      one: 'One change not sent yet is kept on this device: it will be sent',
    );
    return 'Your session has expired. $_temp0 when you sign back in with the same account.';
  }

  @override
  String get offlineServerOutdated =>
      'The server does not support this feature yet: it needs an update. The change stays in the queue.';

  @override
  String get offlineFileMissing => 'The file is no longer on the device.';

  @override
  String get offlineStuckShort => 'Sending on hold';

  @override
  String get offlineStuck =>
      'The server could not save some changes: the app keeps trying on its own.';

  @override
  String get offlineQueueTitle => 'To send';

  @override
  String get offlineQueueEmpty => 'Everything has been sent.';

  @override
  String get offlineDiscard => 'Discard';

  @override
  String get offlineDiscardTitle => 'Discard this change?';

  @override
  String offlineDiscardMessage(String name) {
    return '“$name” will not be sent and will be lost. The others stay in the queue.';
  }

  @override
  String tripShortenNights(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stays',
      one: '1 stay',
    );
    return 'the last nights of $_temp0';
  }

  @override
  String legHomeLocked(String name) {
    return 'It goes through $name’s home: only $name can change the start, the end and the means of transport.';
  }

  @override
  String get passTitle => 'Boarding pass';

  @override
  String get passImport => 'From a boarding pass';

  @override
  String get passUnreadable =>
      'The file can’t be read: you need the boarding pass as a .pkpass file, the one you add to a wallet.';

  @override
  String get passNotBoarding =>
      'This file is another kind of ticket: only boarding passes can be read here.';

  @override
  String get passDestination => 'Where to save it';

  @override
  String get passNewJourney => 'New journey';

  @override
  String passComplete(String ticket) {
    return 'Complete $ticket';
  }

  @override
  String passAddTo(String journey) {
    return 'Add to $journey';
  }

  @override
  String get passDepartureUncertain =>
      'The departure time might be the boarding time: check it on your ticket.';

  @override
  String get passArrivalMissing =>
      'The boarding pass doesn’t say when you arrive: enter it yourself. Without it the ticket stays incomplete and the departure goes in the notes.';

  @override
  String get passArrivalKept =>
      'The boarding pass doesn’t say when you arrive: enter it yourself, otherwise the ticket keeps the times it already has.';

  @override
  String get passTimesMissing =>
      'The times aren’t on the boarding pass: enter them yourself, or leave them empty and complete the ticket later. Times are local.';

  @override
  String passOutsideTrip(String date) {
    return '$date is outside the trip dates.';
  }

  @override
  String get passReplace => 'Replace what is already there';

  @override
  String passReplaceHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count details differ from the ticket in the trip.',
      one: 'One detail differs from the ticket in the trip.',
    );
    return '$_temp0';
  }

  @override
  String get passAttach => 'Add the file to the documents';

  @override
  String get passAttachHint =>
      'The whole group sees it, with the passenger’s name and the barcode.';

  @override
  String passDepartureNote(String date, String time) {
    return 'Departure read from the boarding pass: $date, $time';
  }

  @override
  String get passDepartureRequired =>
      'Enter the departure time too, or remove the arrival time.';

  @override
  String get passSaved => 'Ticket saved.';

  @override
  String get passSavedAttached =>
      'Ticket saved. The file reaches the documents as soon as there is a connection.';

  @override
  String get incomingTripTitle => 'Which trip?';

  @override
  String get incomingNoTrips =>
      'There are no trips you can edit: create one and share again.';

  @override
  String get incomingUnsupported =>
      'From another app you can add PDFs, images, text files, boarding passes and place links.';

  @override
  String get incomingUnreadable =>
      'The shared file can’t be read: try again from the other app.';

  @override
  String get incomingContinue => 'Continue';

  @override
  String get incomingPlaceTitle => 'Save a place';

  @override
  String get incomingPlaceLooking => 'Looking up the place in the link…';

  @override
  String get incomingPlacePoint => 'The point in the link';

  @override
  String get incomingPlaceName => 'Place name';

  @override
  String get incomingPlaceNameRequired => 'Give the place a name.';

  @override
  String get incomingPlacePick => 'Choose the place to save.';

  @override
  String get incomingPlaceResults =>
      'Or one of these, with address and opening hours';

  @override
  String get incomingPlaceTrip => 'Also add to a trip';

  @override
  String get incomingPlaceNoTrip => 'Only to my places';

  @override
  String get incomingPlaceDay => 'Day';

  @override
  String incomingPlaceSaved(String name) {
    return '“$name” is in your places.';
  }

  @override
  String incomingPlaceAdded(String name) {
    return '“$name” is in the trip and in your places.';
  }
}
