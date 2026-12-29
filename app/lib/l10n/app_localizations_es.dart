// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Travel Planner';

  @override
  String get commonRetry => 'Reintentar';

  @override
  String get commonCancel => 'Cancelar';

  @override
  String get commonClose => 'Cerrar';

  @override
  String get commonSave => 'Guardar';

  @override
  String get commonDelete => 'Eliminar';

  @override
  String get navTrips => 'Viajes';

  @override
  String get navPlaces => 'Lugares';

  @override
  String get navUsers => 'Usuarios';

  @override
  String get navAccount => 'Cuenta';

  @override
  String get navNotifications => 'Avisos';

  @override
  String get notificationsTitle => 'Notificaciones';

  @override
  String get notificationsMarkAllRead => 'Marcar todas como leídas';

  @override
  String get notificationsEmptyTitle => 'Ninguna notificación';

  @override
  String get notificationsEmptyBody =>
      'Aquí verás los cambios de los demás en los viajes en los que participas y los gastos que te afectan.';

  @override
  String get notificationsLoadMore => 'Mostrar anteriores';

  @override
  String notifTripChanged(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ha hecho $count cambios en el itinerario',
      one: 'ha modificado el itinerario',
    );
    return '$actor $_temp0';
  }

  @override
  String notifMemberAdded(String actor, String role) {
    return '$actor te ha añadido al viaje ($role)';
  }

  @override
  String notifRoleChanged(String actor, String role) {
    return '$actor ha cambiado tu rol: $role';
  }

  @override
  String notifMemberRemoved(String actor) {
    return '$actor te ha quitado del viaje';
  }

  @override
  String notifExpenseAdded(String actor, String subject, String amount) {
    return '$actor ha añadido el gasto “$subject” ($amount)';
  }

  @override
  String notifExpenseChanged(String actor, String subject, String amount) {
    return '$actor ha modificado el gasto “$subject” ($amount)';
  }

  @override
  String notifExpenseDeleted(String actor, String subject) {
    return '$actor ha eliminado el gasto “$subject”';
  }

  @override
  String notifAttachmentAdded(String actor, String subject) {
    return '$actor ha subido “$subject”';
  }

  @override
  String notifTripDeleted(String actor) {
    return '$actor ha eliminado el viaje';
  }

  @override
  String get notifJustNow => 'ahora';

  @override
  String notifMinutesAgo(int minutes) {
    return 'hace $minutes min';
  }

  @override
  String notifHoursAgo(int hours) {
    return 'hace $hours h';
  }

  @override
  String notifYesterday(String time) {
    return 'ayer, $time';
  }

  @override
  String get errorNoServer =>
      'No se puede contactar con el servidor. Comprueba la conexión y vuelve a intentarlo.';

  @override
  String errorGeneric(int code) {
    return 'Se ha producido un error (código $code). Vuelve a intentarlo.';
  }

  @override
  String get offlineNotSaved =>
      'Estás sin conexión y estos datos no están guardados en el dispositivo. Vuelve a intentarlo cuando vuelva la conexión.';

  @override
  String get offlineNeedsConnection =>
      'Estás sin conexión: este cambio requiere conexión. Sin conexión puedes cambiar los detalles de paradas, días y trayectos, no los horarios de los billetes.';

  @override
  String offlineEditStop(String name) {
    return 'Modificación de la parada “$name”';
  }

  @override
  String offlineDeleteStop(String name) {
    return 'Eliminación de la parada “$name”';
  }

  @override
  String offlineEditDay(String day) {
    return 'Modificación de $day';
  }

  @override
  String offlineDeleteExpense(String name) {
    return 'Eliminación del gasto “$name”';
  }

  @override
  String offlineNewExpense(String name) {
    return 'Nuevo gasto “$name”';
  }

  @override
  String offlineEditExpense(String name) {
    return 'Modificación del gasto “$name”';
  }

  @override
  String get formerMember => 'Ex participante';

  @override
  String get loginTagline => 'Lugares, días y rutas en un único plan.';

  @override
  String get loginTitle => 'Iniciar sesión';

  @override
  String get loginHint =>
      'Entras con tu cuenta de Travel Planner, la misma de las fotos: se abre la página de acceso y luego vuelves aquí.';

  @override
  String get loginInviteOnly =>
      'Si aún no tienes una cuenta, pide al administrador que la cree.';

  @override
  String get loginErrorUnauthorized =>
      'Tu cuenta no está habilitada en Travel Planner. Pide al administrador que te añada.';

  @override
  String get loginErrorExpired => 'El acceso ha caducado. Vuelve a intentarlo.';

  @override
  String get loginErrorDisabled => 'El administrador ha bloqueado tu cuenta.';

  @override
  String get loginErrorUnavailable =>
      'El servicio de acceso no responde. Vuelve a intentarlo en unos minutos.';

  @override
  String get loginErrorFailed => 'No se ha podido entrar. Vuelve a intentarlo.';

  @override
  String get loginErrorNetwork =>
      'Servidor no disponible. Comprueba la conexión y vuelve a intentarlo.';

  @override
  String get fieldEmail => 'Email';

  @override
  String get adminNever => 'Nunca';

  @override
  String get adminManageUsers => 'Gestionar usuarios';

  @override
  String adminUsersHint(String access, String admin) {
    return 'Los usuarios y los grupos se gestionan en la página de usuarios: quien está en el grupo «$access» puede entrar, quien está en «$admin» es administrador. Una cuenta aparece aquí después del primer acceso. Al bloquearla aquí, sus sesiones se cierran enseguida.';
  }

  @override
  String get fieldName => 'Nombre';

  @override
  String get fieldRole => 'Rol';

  @override
  String get adminLastLogin => 'Último acceso';

  @override
  String adminLastLoginValue(String value) {
    return 'Último acceso: $value';
  }

  @override
  String get adminActive => 'Activo';

  @override
  String get roleUser => 'Usuario';

  @override
  String get roleAdmin => 'Administrador';

  @override
  String get accountLogoutPendingTitle => '¿Salir sin enviar los cambios?';

  @override
  String accountLogoutPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Hay $count cambios hechos sin conexión que aún no se han enviado: si sales, se perderán. Vuelve a conectarte para enviarlos.',
      one: 'Hay un cambio hecho sin conexión que aún no se ha enviado: si sales, se perderá. Vuelve a conectarte para enviarlo.',
    );
    return '$_temp0';
  }

  @override
  String get accountLogoutAnyway => 'Salir de todos modos';

  @override
  String get accountLogout => 'Cerrar sesión';

  @override
  String get accountLanguage => 'Idioma';

  @override
  String get languageSystem => 'Dispositivo';

  @override
  String get accountTheme => 'Tema';

  @override
  String get themeSystem => 'Dispositivo';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get placeCategorySight => 'Para ver';

  @override
  String get placeCategoryMuseum => 'Museo';

  @override
  String get placeCategoryRestaurant => 'Restaurante';

  @override
  String get placeCategoryCafe => 'Cafetería';

  @override
  String get placeCategoryBar => 'Bar';

  @override
  String get placeCategoryShop => 'Tienda';

  @override
  String get placeCategoryPark => 'Parque';

  @override
  String get placeCategoryViewpoint => 'Mirador';

  @override
  String get placeCategoryAccommodation => 'Alojamiento';

  @override
  String get placeCategoryTransport => 'Transporte';

  @override
  String get placeCategoryOther => 'Otro';

  @override
  String get placesDeleteTitle => '¿Eliminar el lugar?';

  @override
  String placesDeleteBody(String name) {
    return '“$name” desaparecerá de tus lugares. Las paradas de los viajes que lo usan se mantienen.';
  }

  @override
  String get placesAdd => 'Añadir lugar';

  @override
  String get placesSearchHint => 'Buscar en tus lugares';

  @override
  String get placesEmptyTitle => 'Ningún lugar guardado';

  @override
  String get placesEmptyBody =>
      'Guarda museos, restaurantes y miradores que quieras ver: los encontrarás aquí cuando prepares los días de un viaje.';

  @override
  String get placesNoMatch => 'Ningún lugar coincide con la búsqueda.';

  @override
  String deleteNamed(String name) {
    return 'Eliminar $name';
  }

  @override
  String placesSaved(String name) {
    return '“$name” guardado en tus lugares.';
  }

  @override
  String get placesSearchOsm => 'Buscar en OpenStreetMap';

  @override
  String get placesCollectionOptional => 'Colección (opcional)';

  @override
  String get placesNoCollection => 'Ninguna';

  @override
  String get placesSearchPrompt =>
      'Escribe el nombre de un lugar, una calle o una ciudad.';

  @override
  String get placesNoResults => 'Sin resultados.';

  @override
  String get modeWalk => 'A pie';

  @override
  String get modeBike => 'Bici';

  @override
  String get modeCar => 'Coche';

  @override
  String get modeTransit => 'Transporte';

  @override
  String get modeWalkPhrase => 'a pie';

  @override
  String get modeBikePhrase => 'en bici';

  @override
  String get modeCarPhrase => 'en coche';

  @override
  String get modeTransitPhrase => 'en transporte público';

  @override
  String get roleViewer => 'Puede ver';

  @override
  String get roleEditor => 'Puede editar';

  @override
  String get roleOwner => 'Propietario';

  @override
  String get transitBus => 'Bus';

  @override
  String get transitTram => 'Tranvía';

  @override
  String get transitSubway => 'Metro';

  @override
  String get transitRail => 'Tren';

  @override
  String get transitFunicular => 'Funicular';

  @override
  String get transitFerry => 'Ferry';

  @override
  String get transitWalk => 'A pie';

  @override
  String get transitCableCar => 'Teleférico';

  @override
  String transitThen(Object first, Object next) {
    return '$first, luego $next';
  }

  @override
  String get expenseLodging => 'Alojamiento';

  @override
  String get expenseTransport => 'Transporte';

  @override
  String get expenseFood => 'Comida';

  @override
  String get expenseTickets => 'Entradas y visitas';

  @override
  String get expenseShopping => 'Compras';

  @override
  String get expenseOther => 'Otro';

  @override
  String get tripsTitle => 'Tus viajes';

  @override
  String get tripsNew => 'Nuevo viaje';

  @override
  String get tripsEmptyTitle => 'Ningún viaje previsto';

  @override
  String get tripsEmptyBody =>
      'Crea un viaje con las fechas: los días se preparan solos, luego añade las paradas desde tus lugares.';

  @override
  String tripsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count días',
      one: '1 día',
    );
    return '$_temp0';
  }

  @override
  String tripsStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paradas',
      one: '1 parada',
    );
    return '$_temp0';
  }

  @override
  String tripsMembers(int count) {
    return '$count participantes';
  }

  @override
  String get tripsAvailableOffline => 'Disponible sin conexión';

  @override
  String get tripsSharedEdit => 'Compartido contigo, puedes editarlo';

  @override
  String get tripsSharedView => 'Compartido contigo en solo lectura';

  @override
  String get tripFormDatesHelp => 'Fechas del viaje';

  @override
  String get tripFormConfirm => 'Confirmar';

  @override
  String get tripFormNameRequired => 'Ponle un nombre al viaje.';

  @override
  String get tripFormDatesRequired => 'Elige las fechas de inicio y fin.';

  @override
  String get tripFormEditTitle => 'Editar viaje';

  @override
  String get tripFormNameHint => 'Ej. Roma en primavera';

  @override
  String get tripFormDates => 'Fechas';

  @override
  String get tripFormDaysHint => 'Se crea un día por cada fecha.';

  @override
  String tripFormEditDays(int count) {
    return '$count días. Si mueves el inicio, los días se mueven junto con sus paradas.';
  }

  @override
  String tripFormNewDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se crearán $count días.',
      one: 'Se creará 1 día.',
    );
    return '$_temp0';
  }

  @override
  String get tripFormCreate => 'Crear viaje';

  @override
  String get tripShortenTitle => '¿Acortar el viaje?';

  @override
  String tripShortenDays(String dates) {
    return 'Con las nuevas fechas se quitan los días del $dates.';
  }

  @override
  String get tripShortenLost => 'Se eliminan:';

  @override
  String tripShortenDiary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entradas del diario',
      one: '1 entrada del diario',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenNotes => 'título y notas del día';

  @override
  String tripShortenLodgings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alojamientos',
      one: '1 alojamiento',
    );
    return '$_temp0';
  }

  @override
  String tripShortenTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count desplazamientos',
      one: '1 desplazamiento',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenUnlinked => 'Se quedan en el viaje, sin día:';

  @override
  String tripShortenExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gastos',
      one: '1 gasto',
    );
    return '$_temp0';
  }

  @override
  String tripShortenDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documentos',
      one: '1 documento',
    );
    return '$_temp0';
  }

  @override
  String tripShortenProposals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count propuestas',
      one: '1 propuesta',
    );
    return '$_temp0';
  }

  @override
  String get tripShortenHint =>
      'Para conservarlos, cancela y muévelos antes a un día que se quede.';

  @override
  String get tripShortenConfirm => 'Acortar';

  @override
  String get membersTitle => 'Participantes';

  @override
  String get membersIntro =>
      'Quien participa ve el viaje. Quien puede editar añade y mueve las paradas; el propietario gestiona también los participantes.';

  @override
  String get membersAddPerson => 'Añadir a una persona';

  @override
  String get membersNeedsAccount =>
      'Debe tener ya una cuenta: las cuentas las crea el administrador.';

  @override
  String get membersAdd => 'Añadir';

  @override
  String membersYou(String name) {
    return '$name (tú)';
  }

  @override
  String membersChangeRole(String name) {
    return 'Cambiar rol de $name';
  }

  @override
  String get membersLeave => 'Salir del viaje';

  @override
  String get membersRemove => 'Quitar del viaje';

  @override
  String get membersLeaveShort => 'Salir';

  @override
  String get tripSomeoneElse => 'Otro participante';

  @override
  String tripUpdatedBy(String name) {
    return '$name ha actualizado el viaje';
  }

  @override
  String get tripDeletedTitle => 'El viaje se ha eliminado';

  @override
  String get tripRevokedTitle => 'Ya no participas en este viaje';

  @override
  String get tripDeletedBody =>
      'Un propietario ha eliminado el viaje con todos los días y las paradas.';

  @override
  String get tripRevokedBody =>
      'Un propietario te ha quitado de los participantes: ya no puedes ver el viaje.';

  @override
  String get tripBackToTrips => 'Volver a los viajes';

  @override
  String get tripDeleteTitle => '¿Eliminar el viaje?';

  @override
  String tripDeleteBody(String name) {
    return '“$name” se eliminará con todos los días y las paradas, también para los demás participantes.';
  }

  @override
  String get tripDelete => 'Eliminar viaje';

  @override
  String get tripShowStops => 'Paradas';

  @override
  String get tripShowMap => 'Mapa';

  @override
  String get tripSectionPlan => 'Itinerario';

  @override
  String get tripSectionBudget => 'Gastos';

  @override
  String get tripSectionDocuments => 'Documentos';

  @override
  String get tripSectionPhotos => 'Fotos';

  @override
  String get photosOffTitle => 'Fotos no activadas';

  @override
  String get photosOffBody =>
      'Este servidor no está conectado a Immich: quien lo gestiona puede activarlo siguiendo la guía.';

  @override
  String get photosLoadFailed => 'No se pueden cargar las fotos.';

  @override
  String get photosEmptyTitle => 'Aún no hay fotos';

  @override
  String get photosEmptyBody =>
      'Añade las fotos del viaje: van a un álbum de Immich compartido con los participantes y aquí se ordenan por día y parada.';

  @override
  String get photosAdd => 'Añadir fotos';

  @override
  String photosUploading(int done, int total) {
    return 'Subiendo $done de $total…';
  }

  @override
  String photosUploaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotos subidas',
      one: '1 foto subida',
      zero: 'Ninguna foto subida',
    );
    return '$_temp0';
  }

  @override
  String photosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count archivos superan',
      one: '1 archivo supera',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'se han subido',
      one: 'se ha subido',
    );
    return '$_temp0 los $mb MB y no $_temp1.';
  }

  @override
  String videosTooLarge(int count, int mb) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vídeos superan',
      one: '1 vídeo supera',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'se han subido',
      one: 'se ha subido',
    );
    return '$_temp0 los $mb MB y no $_temp1.';
  }

  @override
  String get photosOpenImmich => 'Abrir en Immich';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotos',
      one: '1 foto',
    );
    return '$_temp0';
  }

  @override
  String get photosHint =>
      'Con la app de Immich también puedes añadir las fotos directamente al álbum compartido: el lugar y la hora son los de la toma.';

  @override
  String get photosElsewhere => 'Durante el día';

  @override
  String get photosOutside => 'Fuera de las fechas del viaje';

  @override
  String get photosByDay => 'Por día';

  @override
  String get photosByPerson => 'Por persona';

  @override
  String get photosUnknownPerson => 'Otras fotos';

  @override
  String get photosDerivedLocation => 'ubicación de la parada';

  @override
  String get photosGroupingReadOnly => 'Lo elige quien puede editar el viaje';

  @override
  String get photosOpenOriginal => 'Abrir el original';

  @override
  String get photosPlayVideo => 'Ver el vídeo';

  @override
  String tripSectionDocumentsCount(int count) {
    return 'Documentos ($count)';
  }

  @override
  String tripSavedToday(String time) {
    return 'Datos de las $time';
  }

  @override
  String tripSavedOn(String date, String time) {
    return 'Datos del $date, $time';
  }

  @override
  String get tripMoreActions => 'Más acciones';

  @override
  String get tripMenuEdit => 'Editar nombre y fechas';

  @override
  String get tripMenuLodgings => 'Alojamientos';

  @override
  String get tripMenuOfflineMap => 'Mapa sin conexión';

  @override
  String get tripMenuExport => 'Exportar';

  @override
  String get tripMenuCopy => 'Duplicar';

  @override
  String get copyTripTitle => 'Duplicar el viaje';

  @override
  String get copyTripIntro =>
      'Un viaje nuevo con los mismos días, paradas y alojamientos, a partir de otra fecha. Los participantes, gastos y documentos no se copian.';

  @override
  String copyTripDefaultName(String name) {
    return 'Copia de $name';
  }

  @override
  String get copyTripStart => 'Fecha de inicio';

  @override
  String get copyTripStartRequired => 'Elige cuándo empieza la copia.';

  @override
  String get copyTripSubmit => 'Duplicar';

  @override
  String copyTripDone(String name) {
    return 'Creado «$name»';
  }

  @override
  String get dayCopy => 'Copiar el día';

  @override
  String dayNumber(int day) {
    return 'Día $day';
  }

  @override
  String get copyDayTitle => 'Copiar el día';

  @override
  String copyDayIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Las $count paradas se añaden',
      one: 'La parada se añade',
    );
    return '$_temp0 al final del día elegido, con los trayectos y las horas fijadas.';
  }

  @override
  String get copyDayTrip => 'Viaje';

  @override
  String get copyDayDay => 'Día';

  @override
  String get copyDayAppendHint =>
      'Si el día está vacío, toma también el título, las notas, la hora de salida y el medio.';

  @override
  String get copyDayNoTrips =>
      'No tienes viajes que puedas editar: duplica el viaje para tener uno tuyo.';

  @override
  String get copyDayLoadFailed => 'No puedo cargar los días de este viaje.';

  @override
  String get copyDaySubmit => 'Copiar';

  @override
  String copyDayDone(int day) {
    return 'Paradas copiadas al día $day';
  }

  @override
  String copyDayDoneOther(int day, String name) {
    return 'Paradas copiadas al día $day de «$name»';
  }

  @override
  String get exportTitle => 'Exportar el viaje';

  @override
  String get exportPdf => 'Itinerario en PDF';

  @override
  String get exportPdfHint =>
      'Días, horarios, trayectos y alojamientos, para imprimir o llevar en el móvil';

  @override
  String get exportCalendar => 'Calendario (.ics)';

  @override
  String get exportCalendarHint =>
      'Paradas y alojamientos en Google Calendar, Outlook, Apple Calendar…';

  @override
  String get exportGpx => 'Tracks GPX';

  @override
  String get exportGpxHint =>
      'Rutas y paradas para OsmAnd, Organic Maps, Komoot…';

  @override
  String get exportNote =>
      'El archivo refleja el viaje tal como está ahora: tras un cambio hay que exportarlo de nuevo.';

  @override
  String get exportOffline => 'Para exportar necesitas conexión.';

  @override
  String get exportFailed => 'No se ha podido abrir el archivo exportado.';

  @override
  String get tripReadOnly => 'Solo lectura';

  @override
  String get tripSavedCopyHint =>
      'Copia guardada en el dispositivo: los cambios de los demás llegarán cuando vuelva la conexión.';

  @override
  String get tripLodgingsSet => 'Indica dónde duermes';

  @override
  String get tripLodgingsManage => 'Gestionar';

  @override
  String get tripLodgingsSeeAll => 'Ver todos';

  @override
  String get tripNoStops => 'Ninguna parada';

  @override
  String get tripMapEmpty =>
      'Las paradas del día aparecerán aquí, con las rutas entre una y otra.';

  @override
  String offlineToSendShort(int count) {
    return '$count por enviar';
  }

  @override
  String offlineToSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cambios por enviar',
      one: '1 cambio por enviar',
    );
    return '$_temp0';
  }

  @override
  String get offlineBarShort => 'Sin conexión';

  @override
  String get offlineBar =>
      'Estás sin conexión. Usas los datos guardados en el dispositivo; los cambios en los detalles de paradas y días se enviarán cuando vuelva la conexión.';

  @override
  String get offlineSendingShort => 'Enviando cambios…';

  @override
  String get offlineSending => 'Enviando los cambios hechos sin conexión…';

  @override
  String get offlineServerUnreachable =>
      'El servidor todavía no está disponible.';

  @override
  String offlineSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Enviados $count cambios hechos sin conexión',
      one: 'Enviado el cambio hecho sin conexión',
    );
    return '$_temp0';
  }

  @override
  String offlineRejectedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cambios hechos sin conexión no se han aplicado',
      one: 'Un cambio hecho sin conexión no se ha aplicado',
    );
    return '$_temp0';
  }

  @override
  String offlineOthersSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Los otros $count se han enviado.',
      one: 'Otro se ha enviado.',
    );
    return '$_temp0';
  }

  @override
  String get offlineRejectedHint =>
      'El viaje muestra ahora los datos actualizados: puedes rehacer los cambios si todavía los necesitas.';

  @override
  String get commonGotIt => 'Entendido';

  @override
  String liveInTrip(String name) {
    return '$name está en el viaje';
  }

  @override
  String liveViewingDay(String name, int day, String date) {
    return '$name está mirando el día $day ($date)';
  }

  @override
  String liveNotConnected(String name) {
    return '$name · no conectado';
  }

  @override
  String get liveReconnecting => 'Reconectando…';

  @override
  String get liveOffHint =>
      'Los cambios de los demás aparecerán cuando vuelva la conexión. Los tuyos se guardan como siempre.';

  @override
  String get liveOff => 'Actualizaciones en directo desactivadas';

  @override
  String get offlineMapInterrupted =>
      'Descarga interrumpida. Comprueba la conexión y vuelve a intentarlo.';

  @override
  String get omPreparing => 'Preparando la descarga…';

  @override
  String get omDownloading => 'Descargando el mapa';

  @override
  String omProgress(String done, String total) {
    return '$done de $total';
  }

  @override
  String get omCanClose => 'Puedes cerrar esta ventana: la descarga continúa.';

  @override
  String get omCancelDownload => 'Cancelar descarga';

  @override
  String omDownloadedAt(String date, String time) {
    return 'Descargado el $date a las $time';
  }

  @override
  String omOnDevice(String size) {
    return '$size en el dispositivo';
  }

  @override
  String get omStale =>
      'Has añadido lugares después de la descarga: actualiza el mapa para verlos también sin conexión.';

  @override
  String get omCoverage =>
      'Las paradas, los alojamientos y las calles de alrededor se ven también sin conexión; el resto de la zona, con menos detalle.';

  @override
  String get omUpdate => 'Actualizar';

  @override
  String get omIntro =>
      'Descarga en el móvil el mapa de los lugares del viaje para consultarlo también sin conexión: las calles alrededor de paradas y alojamientos y, con menos detalle, el resto de la zona.';

  @override
  String get omNoPlaces =>
      'Añade paradas o alojamientos para descargar el mapa de su zona.';

  @override
  String get omNeedsConnection => 'Necesitas conexión para descargar el mapa.';

  @override
  String get omComputing => 'Calculando el tamaño…';

  @override
  String omSize(String size) {
    return 'Ocupa unos $size.';
  }

  @override
  String get omDownload => 'Descargar';

  @override
  String get routeGone => 'Este trayecto ya no existe.';

  @override
  String routeMaxWaypoints(int count) {
    return 'Como máximo $count puntos de paso por trayecto.';
  }

  @override
  String get routeRemovePoint => 'Quitar este punto';

  @override
  String get routeEstimateSuffix => ' (estimación)';

  @override
  String get routeTapToAdd =>
      'Toca el mapa en los puntos por los que quieres pasar: la ruta se recalcula.';

  @override
  String routeTapToEdit(int count) {
    return 'Toca un punto blanco para quitarlo, o el mapa para añadir otro (como máximo $count).';
  }

  @override
  String get routeClearAll => 'Quitar todos los puntos';

  @override
  String get commonDone => 'Hecho';

  @override
  String routeTitle(String name) {
    return 'Calles hacia $name';
  }

  @override
  String get addStopTitle => 'Añadir parada';

  @override
  String get addStopUsed => 'Ya en este día';

  @override
  String get addStopMine => 'Mis lugares';

  @override
  String get addStopSearchNew => 'Buscar nuevos';

  @override
  String get addStopFilterHint => 'Filtra por nombre o dirección';

  @override
  String get addStopSearchHint => 'Ej. Coliseo, Trastevere, Via del Corso';

  @override
  String get addStopNoSaved =>
      'Todavía no tienes lugares guardados. Pasa a “Buscar nuevos” para encontrar uno en OpenStreetMap.';

  @override
  String get addStopNoMatch =>
      'Ningún lugar guardado coincide. Prueba con “Buscar nuevos”.';

  @override
  String get addStopTypeMore =>
      'Escribe al menos dos letras: el lugar elegido se guarda también en tus lugares.';

  @override
  String get addStopNoResults =>
      'Sin resultados. Prueba con otro nombre o añade la ciudad.';

  @override
  String stopMoved(String name, String date) {
    return '“$name” movida al $date.';
  }

  @override
  String stopRemoved(String name) {
    return '“$name” quitada del día.';
  }

  @override
  String get dayFreeTitle => 'Día libre';

  @override
  String get dayFreeBodyEdit =>
      'Añade las paradas desde tus lugares guardados o buscándolas en OpenStreetMap: los horarios se calculan solos.';

  @override
  String get dayFreeBody => 'Todavía no hay paradas en este día.';

  @override
  String dayHeading(int day, String date) {
    return 'Día $day, $date';
  }

  @override
  String get dayUntitled => 'Día sin título';

  @override
  String get dayEdit => 'Editar día';

  @override
  String dayStartsAt(String time) {
    return 'Salida $time';
  }

  @override
  String dayDefaultMode(String mode) {
    return 'Por defecto $mode';
  }

  @override
  String dayExpectedEnd(String time) {
    return 'Fin previsto $time';
  }

  @override
  String dayExpectedArrival(String time) {
    return 'Llegada prevista $time';
  }

  @override
  String nextDaySuffix(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: ' ($days días después)',
      one: ' (día siguiente)',
    );
    return '$_temp0';
  }

  @override
  String dayTravelTime(String duration) {
    return '$duration en movimiento';
  }

  @override
  String get dayEstimatedSuffix => ' (estimados)';

  @override
  String get dayPartlyEstimatedSuffix => ' (en parte estimados)';

  @override
  String dayLate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count horarios no respetados',
      one: '1 horario no respetado',
    );
    return '$_temp0';
  }

  @override
  String dayClosed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paradas fuera del horario de apertura',
      one: '1 parada fuera del horario de apertura',
    );
    return '$_temp0';
  }

  @override
  String get weatherClear => 'Despejado';

  @override
  String get weatherPartlyCloudy => 'Poco nuboso';

  @override
  String get weatherCloudy => 'Nublado';

  @override
  String get weatherFog => 'Niebla';

  @override
  String get weatherDrizzle => 'Llovizna';

  @override
  String get weatherRain => 'Lluvia';

  @override
  String get weatherShowers => 'Chubascos';

  @override
  String get weatherSnow => 'Nieve';

  @override
  String get weatherThunderstorm => 'Tormenta';

  @override
  String weatherRainChance(int percent) {
    return 'lluvia $percent%';
  }

  @override
  String weatherAt(String place) {
    return 'Previsión para $place';
  }

  @override
  String weatherSource(String source) {
    return 'Tiempo: $source';
  }

  @override
  String weatherOutdoor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Lluvia probable: plantéate mover las $count paradas al aire libre',
      one: 'Lluvia probable: plantéate mover la parada al aire libre',
    );
    return '$_temp0';
  }

  @override
  String get dayOptimize => 'Optimizar el orden';

  @override
  String get anchorSuggested => 'Sugerido por los alojamientos';

  @override
  String get anchorLodging => 'Alojamiento elegido';

  @override
  String get anchorPoint => 'Punto elegido';

  @override
  String get anchorStart => 'Salida';

  @override
  String get anchorEnd => 'Llegada';

  @override
  String stopAt(String time) {
    return 'A las $time';
  }

  @override
  String stopLate(String duration) {
    return 'Llegada $duration después de la hora fijada';
  }

  @override
  String stopWait(String duration) {
    return '$duration libres antes de esta parada';
  }

  @override
  String get stopActions => 'Acciones de la parada';

  @override
  String get stopEdit => 'Editar';

  @override
  String get stopMove => 'Mover a otro día';

  @override
  String get stopRemove => 'Quitar del día';

  @override
  String get dragToReorder => 'Arrastra para reordenar';

  @override
  String openingHoursSuffix(String hours) {
    return ' (horario del día: $hours)';
  }

  @override
  String openingBefore(String time) {
    return 'Se llega antes de la apertura: abre a las $time';
  }

  @override
  String openingClosesDuring(String time) {
    return 'Cierra a las $time, antes del final de la visita';
  }

  @override
  String get openingAfter => 'Se llega después del cierre';

  @override
  String get estimateDisabled =>
      'El cálculo de rutas no está activo en el servidor: tiempo estimado según la distancia en línea recta.';

  @override
  String get estimateUnavailable =>
      'El servicio de rutas no responde: tiempo estimado según la distancia en línea recta. Vuelve a abrirlo más tarde para la ruta real.';

  @override
  String get estimateNoRoute =>
      'No se ha encontrado ninguna ruta con este medio: tiempo estimado según la distancia en línea recta.';

  @override
  String get estimatePending =>
      'Ruta en cálculo: por ahora, un tiempo estimado según la distancia en línea recta.';

  @override
  String get estimate => 'estimación';

  @override
  String get legIndicativeTimes => 'Horarios orientativos';

  @override
  String legDepartArrive(String departure, String arrival) {
    return 'Salida $departure, llegada $arrival';
  }

  @override
  String legUseDayMode(String mode) {
    return 'Usar el medio del día ($mode)';
  }

  @override
  String get legBeyondCalendar =>
      'Horarios orientativos: la fecha va más allá del calendario publicado por la compañía, se usan los servicios del mismo día de la semana.';

  @override
  String get legPickStreets => 'Elige las calles en el mapa';

  @override
  String legEditWaypoints(int count) {
    return 'Editar los puntos de paso ($count)';
  }

  @override
  String get legRoute => 'Ruta';

  @override
  String get legRoutes => 'Rutas posibles';

  @override
  String get legHowToGetThere => 'Cómo llegar';

  @override
  String legTransfers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transbordos',
      one: '1 transbordo',
    );
    return '$_temp0';
  }

  @override
  String get legRecommended => 'Ruta recomendada';

  @override
  String legAlternative(int n) {
    return 'Alternativa $n';
  }

  @override
  String stepWalkTo(String place) {
    return 'A pie hasta $place';
  }

  @override
  String stepTowards(String headsign) {
    return ' dirección $headsign';
  }

  @override
  String stepBoardAlight(String from, String to) {
    return 'Sube en $from, baja en $to';
  }

  @override
  String get stepStop => 'parada';

  @override
  String get optApplied =>
      'Nuevo orden aplicado: los horarios y trayectos se han recalculado.';

  @override
  String get optNoStops => 'Este día no tiene paradas.';

  @override
  String optIntro(String mode) {
    return 'El orden que reduce los desplazamientos $mode, respetando horas fijas y horarios de apertura. Nada cambia hasta que lo apliques.';
  }

  @override
  String optStartFrom(String name) {
    return 'Sales de $name';
  }

  @override
  String optArriveAt(String name) {
    return 'Llegas a $name';
  }

  @override
  String optFinishAt(String name) {
    return 'Terminas en $name';
  }

  @override
  String get optProposed => 'Orden propuesto';

  @override
  String get optCurrent => 'Orden actual';

  @override
  String get optEstimated =>
      'Tiempos estimados según la distancia en línea recta: el servicio de rutas no está disponible.';

  @override
  String get optKeepCurrent => 'Mantener el orden actual';

  @override
  String get optApply => 'Aplicar';

  @override
  String get optAlreadyBest => 'El orden actual ya es el mejor encontrado.';

  @override
  String get optTravelling => 'En movimiento';

  @override
  String get optDayEnd => 'Fin del día';

  @override
  String optArrivalAt(String name) {
    return 'Llegada a $name';
  }

  @override
  String get optLate => 'Retraso en las horas fijas';

  @override
  String get optClosed => 'Paradas fuera del horario de apertura';

  @override
  String optWasNumber(int n) {
    return 'antes era la $n.ª';
  }

  @override
  String optLateBy(String duration) {
    return '$duration de retraso';
  }

  @override
  String get optOutsideHours => 'fuera del horario de apertura';

  @override
  String lodgingNights(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count noches',
      one: '1 noche',
    );
    return '$_temp0, del $from al $to';
  }

  @override
  String get lodgingsIntro =>
      'El alojamiento pasa a ser la salida recomendada de la mañana siguiente y la llegada de la noche, también al optimizar el orden. En cada día puedes elegir otro punto.';

  @override
  String get lodgingsNone => 'No hay alojamientos indicados.';

  @override
  String lodgingsUncovered(String dates) {
    return 'Sin alojamiento la noche del $dates';
  }

  @override
  String get lodgingsAdd => 'Añadir alojamiento';

  @override
  String get lodgingWhere => '¿Dónde duermes?';

  @override
  String get lodgingWhereHint => 'Hotel, apartamento, camping…';

  @override
  String get lodgingPlaceRequired => 'Elige dónde está el alojamiento.';

  @override
  String lodgingRemoved(String name) {
    return '“$name” quitado de los alojamientos.';
  }

  @override
  String get lodgingNew => 'Nuevo alojamiento';

  @override
  String get lodgingEdit => 'Editar alojamiento';

  @override
  String get lodgingPickPlace => 'Elige el lugar';

  @override
  String get lodgingPickPlaceHint =>
      'De tus lugares o buscándolo en OpenStreetMap';

  @override
  String get lodgingTapToChange => 'Toca para cambiar';

  @override
  String get lodgingFirstNight => 'Primera noche';

  @override
  String get lodgingNightsField => 'Noches';

  @override
  String lodgingCheckout(String date) {
    return 'Salida $date';
  }

  @override
  String get lodgingNotes => 'Notas (reserva, horario del check-in…)';

  @override
  String get planClearTime => 'Quitar hora';

  @override
  String get dayTitleField => 'Título';

  @override
  String get dayTitleHint => 'P. ej. Roma antigua';

  @override
  String get dayStartTime => 'Hora de salida';

  @override
  String get dayStartTimeHelp =>
      'Los horarios de las paradas empiezan desde aquí.';

  @override
  String get dayModeField => 'Cómo se desplaza';

  @override
  String get dayModeHelp => 'Se aplica a los trayectos sin medio elegido.';

  @override
  String get dayStartFrom => 'Se sale de';

  @override
  String get dayEndAt => 'Por la noche se llega a';

  @override
  String get fieldNotes => 'Notas';

  @override
  String get anchorCustomHint =>
      'Cualquier punto, p. ej. una etapa de un viaje por carretera';

  @override
  String get anchorNoLodgings =>
      'Añade los alojamientos para tener salida y llegada recomendadas.';

  @override
  String get anchorAutoNone => 'Recomendado (ningún alojamiento)';

  @override
  String anchorAuto(String name) {
    return 'Recomendado: $name';
  }

  @override
  String get anchorOther => 'Otro punto…';

  @override
  String get anchorNone => 'Ninguno: de la primera a la última parada';

  @override
  String get stopNameRequired => 'El nombre es obligatorio.';

  @override
  String get stopEditTitle => 'Editar parada';

  @override
  String get stopDuration => 'Duración de la visita';

  @override
  String get stopFixedTime => 'Hora fija (opcional)';

  @override
  String get stopFixedTimeHelp =>
      'Para visitas reservadas o citas: la parada no empieza antes de esta hora.';

  @override
  String get stopArrivalTime => 'Hora de llegada';

  @override
  String get stopOpeningHours => 'Horario de apertura';

  @override
  String get stopOpeningHoursHelp =>
      'Opcional, en formato OpenStreetMap: p. ej. Mo-Fr 09:00-13:00,15:00-19:00; Sa 10:00-13:00';

  @override
  String get stopNotesHint => 'Entradas, reservas, qué no perderse';

  @override
  String get moveTo => 'Mover a';

  @override
  String dayStopsLower(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paradas',
      one: '1 parada',
      zero: 'ninguna parada',
    );
    return '$_temp0';
  }

  @override
  String docTooLarge(String name) {
    return '“$name” supera 20 MB: sube una versión más ligera.';
  }

  @override
  String get docUpload => 'Subir documento';

  @override
  String get docEmptyTitle => 'Ningún documento';

  @override
  String get docEmptyBodyEdit =>
      'Sube entradas, reservas y mapas (PDF, imágenes, texto o tarjetas de embarque, hasta 20 MB): todos los participantes los tendrán a mano.';

  @override
  String get docEmptyBody =>
      'Las entradas y reservas que suban los participantes aparecerán aquí.';

  @override
  String docCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documentos',
      one: '1 documento',
    );
    return '$_temp0';
  }

  @override
  String docLinkExpense(String name) {
    return 'Gasto: $name';
  }

  @override
  String docLinkLodging(String name) {
    return 'Alojamiento: $name';
  }

  @override
  String docLinkDay(int day, String name) {
    return 'Día $day, $name';
  }

  @override
  String docOpenFailed(String name) {
    return 'No se ha podido abrir “$name”.';
  }

  @override
  String get docDeleteTitle => '¿Eliminar el documento?';

  @override
  String docDeleteBody(String name) {
    return '“$name” se eliminará también para los demás participantes.';
  }

  @override
  String docDeleted(String name) {
    return '“$name” eliminado.';
  }

  @override
  String docMeta(String size, String name, String date) {
    return '$size, subido por $name $date';
  }

  @override
  String get docActions => 'Acciones del documento';

  @override
  String get docOpen => 'Abrir';

  @override
  String get docDownload => 'Descargar';

  @override
  String get docLinkTo => 'Vincular a…';

  @override
  String docUploaded(String name) {
    return '“$name” subido.';
  }

  @override
  String get docWholeTrip => 'Todo el viaje';

  @override
  String get docLinkTitle => 'Vincular el documento';

  @override
  String get docLinkedTo => 'Vinculado a';

  @override
  String get docLinkedToHelp =>
      'Lo encontrarás junto al día, la parada o el gasto';

  @override
  String get docUploading => 'Subiendo…';

  @override
  String get docUploadShort => 'Subir';

  @override
  String get expenseAdd => 'Añadir gasto';

  @override
  String get expenseEmptyTitle => 'Ningún gasto registrado';

  @override
  String get expenseEmptyBodyEdit =>
      'Apunta alojamientos, entradas y comidas sobre la marcha: verás cuánto cuesta el viaje y quién debe cuánto a quién.';

  @override
  String get expenseEmptyBody =>
      'Cuando los participantes apunten los gastos, aquí verás el total y las cuentas por saldar.';

  @override
  String get expenseFab => 'Gasto';

  @override
  String get budgetTotal => 'Gasto total';

  @override
  String budgetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gastos',
      one: '1 gasto',
    );
    return '$_temp0';
  }

  @override
  String budgetPerPerson(String amount) {
    return '$amount por cabeza';
  }

  @override
  String get budgetByCategory => 'Por categoría';

  @override
  String get budgetBalances => 'Cuentas entre participantes';

  @override
  String budgetFormerMember(String name) {
    return '$name (ya no participa)';
  }

  @override
  String budgetPaidShare(String paid, String share) {
    return 'Ha pagado $paid, parte $share';
  }

  @override
  String budgetGave(String amount) {
    return 'ha dado $amount';
  }

  @override
  String budgetReceived(String amount) {
    return 'ha recibido $amount';
  }

  @override
  String get budgetEven => 'saldado';

  @override
  String get budgetSettled => 'Las cuentas están saldadas';

  @override
  String get budgetToSettle => 'Para saldar';

  @override
  String get budgetNobodyOwes => 'Nadie debe nada a los demás.';

  @override
  String get budgetGivesTo => ' da a ';

  @override
  String get expenseSettlement => 'Reembolso';

  @override
  String get budgetClosed => 'Cuentas cerradas';

  @override
  String get budgetClosedHint =>
      'Todos los reembolsos se han marcado como pagados.';

  @override
  String get budgetReimbursements => 'Reembolsos marcados';

  @override
  String get settleOne => 'Marcar como pagado';

  @override
  String get settleAll => 'Marcar todos';

  @override
  String get settleOneTitle => '¿Marcar como pagado?';

  @override
  String get settleAllTitle => '¿Marcar todos como pagados?';

  @override
  String settleLine(String from, String amount, String to) {
    return '$from ha dado $amount a $to';
  }

  @override
  String get settleHint =>
      'El reembolso cuenta en los saldos (no en el total gastado) y se puede deshacer.';

  @override
  String get settleConfirm => 'Marcar como pagado';

  @override
  String settleDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reembolsos marcados',
      one: 'Reembolso marcado',
    );
    return '$_temp0';
  }

  @override
  String settlementDescription(String from, String to) {
    return 'Reembolso de $from a $to';
  }

  @override
  String get settleUndo => 'Deshacer el reembolso';

  @override
  String get settleUndoTitle => '¿Deshacer el reembolso?';

  @override
  String notifSettlementAdded(String actor, String subject, String amount) {
    return '$actor ha marcado como pagado: $subject ($amount)';
  }

  @override
  String get docWholeTripGroup => 'Todo el viaje';

  @override
  String listAnd(String rest, String last) {
    return '$rest y $last';
  }

  @override
  String get expenseSplitAll => 'dividido entre todos';

  @override
  String expenseSplitOnly(String name) {
    return 'solo para $name';
  }

  @override
  String expenseSplitBetween(String names) {
    return 'dividido entre $names';
  }

  @override
  String expensePaidBy(String name) {
    return 'Pagado por $name';
  }

  @override
  String get formerSuffix => ' (ex)';

  @override
  String get expenseErrDescription => 'Escribe a qué corresponde.';

  @override
  String get expenseErrAmount => 'Importe no válido, p. ej. 12,50.';

  @override
  String get expenseErrRate => 'Indica el cambio.';

  @override
  String get expenseErrPaidBy => '¿Quién ha pagado?';

  @override
  String get expenseErrSplit => 'Elige al menos una persona.';

  @override
  String expenseDeleted(String name) {
    return '“$name” eliminado de los gastos.';
  }

  @override
  String get expenseNew => 'Nuevo gasto';

  @override
  String get expenseEdit => 'Editar gasto';

  @override
  String get expenseDelete => 'Eliminar gasto';

  @override
  String get expenseDescription => 'Descripción';

  @override
  String get expenseDescriptionHint => 'P. ej. Cena en Trastevere';

  @override
  String get expenseAmount => 'Importe';

  @override
  String get expenseCurrency => 'Moneda';

  @override
  String expenseRate(String from, String to) {
    return 'Cambio: 1 $from en $to';
  }

  @override
  String get expenseRateHelp => 'El valor del cambio el día del gasto';

  @override
  String expenseRateEcb(String date) {
    return 'Cambio del BCE del $date';
  }

  @override
  String expenseRateEcbOffline(String date) {
    return 'Último cambio del BCE conocido, del $date (sin conexión)';
  }

  @override
  String expenseRateEcbEquals(String source, String amount) {
    return '$source: equivale a $amount';
  }

  @override
  String expenseRateEquals(String amount) {
    return 'Equivale a $amount';
  }

  @override
  String get expenseCategory => 'Categoría';

  @override
  String get expensePaidByField => 'Pagado por';

  @override
  String get expenseSplitField => 'Dividido entre';

  @override
  String get expenseEveryone => 'Todos';

  @override
  String get expenseOnePerson => 'Todo a cargo de una persona';

  @override
  String expenseAboutEach(String amount) {
    return 'Unos $amount por cabeza';
  }

  @override
  String get expenseDayOptional => 'Día (opcional)';

  @override
  String get expenseStopOptional => 'Parada (opcional)';

  @override
  String get expenseNoStop => 'Ninguna parada en concreto';

  @override
  String get openingClosed => 'Cerrado este día';

  @override
  String get tripAllTrips => 'Todos los viajes';

  @override
  String coverageOutside(int count, String regions) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lugares del viaje están fuera de las zonas cubiertas',
      one: 'Un lugar del viaje está fuera de las zonas cubiertas',
    );
    return '$_temp0 ($regions)';
  }

  @override
  String get coverageRouting => 'allí los tiempos de trayecto son estimados.';

  @override
  String get coverageMap =>
      'allí el mapa es menos detallado y no se descarga para usarlo sin conexión.';

  @override
  String get coverageBoth =>
      'allí los tiempos de trayecto son estimados y el mapa es menos detallado.';

  @override
  String coveragePlaces(String places) {
    return 'Fuera de zona: $places';
  }

  @override
  String coverageMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count más',
      one: 'uno más',
    );
    return '$_temp0';
  }

  @override
  String get coverageHide => 'Ocultar';

  @override
  String get receiptTake => 'Desde recibo';

  @override
  String get receiptTakeFab => 'Recibo';

  @override
  String get receiptTakeFailed =>
      'No se ha podido hacer la foto: introduce el gasto a mano.';

  @override
  String get receiptPhoto => 'Foto del recibo';

  @override
  String get receiptAttach => 'Adjuntar la foto al gasto';

  @override
  String receiptUploadLabel(String name) {
    return 'Foto del recibo “$name”';
  }

  @override
  String get splitModeEqual => 'Partes iguales';

  @override
  String get splitModeShares => 'Partes';

  @override
  String get splitModeAmounts => 'Importes';

  @override
  String expenseSplitByShares(String split) {
    return '$split, por partes';
  }

  @override
  String expenseSplitByAmounts(String split) {
    return '$split, por importes';
  }

  @override
  String expenseSharesSuffix(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'partes',
      one: 'parte',
    );
    return '$_temp0';
  }

  @override
  String get expenseErrShares =>
      'Indica para cada persona una parte mayor que cero (p. ej. 1, 2 o 0,5).';

  @override
  String get expenseErrAmounts =>
      'Los importes de las personas deben sumar el total del gasto.';

  @override
  String get expenseAmountsOk => 'Los importes suman el total.';

  @override
  String expenseAmountsLeft(String amount) {
    return 'Faltan $amount para llegar al total.';
  }

  @override
  String expenseAmountsOver(String amount) {
    return 'Los importes superan el total en $amount.';
  }

  @override
  String photosQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotos en cola: se enviarán en cuanto vuelva la conexión.',
      one: '1 foto en cola: se enviará en cuanto vuelva la conexión.',
    );
    return '$_temp0';
  }

  @override
  String photosPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotos pendientes de envío',
      one: '1 foto pendiente de envío',
    );
    return '$_temp0';
  }

  @override
  String get photosSendNow => 'Enviar ahora';

  @override
  String photoUploadLabel(String name) {
    return 'Foto “$name”';
  }

  @override
  String get photosGrid => 'Lista';

  @override
  String get photosMap => 'Mapa';

  @override
  String photosWithoutPosition(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fotos sin ubicación no están en el mapa.',
      one: '1 foto sin ubicación no está en el mapa.',
    );
    return '$_temp0';
  }

  @override
  String get tripSectionLists => 'Listas';

  @override
  String get checklistTodo => 'Pendientes';

  @override
  String get checklistPacking => 'Equipaje';

  @override
  String checklistProgress(int done, int total) {
    return '$done de $total';
  }

  @override
  String get checklistAddTodo => 'Añade un pendiente';

  @override
  String get checklistAddPacking => 'Añade algo que llevar';

  @override
  String get checklistMoreDetails => 'Más detalles';

  @override
  String get checklistEmptyTodo =>
      'Reservas, entradas, seguro: apunta aquí lo que hay que hacer y repartíos las tareas.';

  @override
  String get checklistEmptyPacking =>
      'Aún no hay nada en la maleta. Un elemento “para cada uno”, como el documento de identidad, lo marca cada persona por su cuenta.';

  @override
  String get checklistEmptyReadOnly => 'La lista aún está vacía.';

  @override
  String get checklistPerPerson => 'Para cada uno';

  @override
  String get checklistPerPersonHint =>
      'Cada uno lo marca por su cuenta, como el documento de identidad.';

  @override
  String checklistPerPersonCount(int done, int total) {
    return 'Para cada uno: $done de $total';
  }

  @override
  String checklistAssignee(String name) {
    return 'Se encarga $name';
  }

  @override
  String checklistDue(String date) {
    return 'Antes del $date';
  }

  @override
  String checklistDoneBy(String name) {
    return 'Hecho por $name';
  }

  @override
  String get checklistNew => 'Nuevo elemento';

  @override
  String get checklistEdit => 'Editar elemento';

  @override
  String get checklistText => 'Elemento';

  @override
  String get checklistAssigneeLabel => 'Quién se encarga';

  @override
  String get checklistNobody => 'Nadie en concreto';

  @override
  String get checklistDueLabel => 'Fecha límite';

  @override
  String get checklistNoDue => 'Sin fecha límite';

  @override
  String get checklistDelete => 'Eliminar elemento';

  @override
  String checklistDeleted(String name) {
    return '“$name” eliminado de las listas';
  }

  @override
  String get checklistErrText => 'Escribe el elemento.';

  @override
  String offlineNewChecklistItem(String name) {
    return 'Nuevo elemento “$name”';
  }

  @override
  String offlineEditChecklistItem(String name) {
    return 'Modificación del elemento “$name”';
  }

  @override
  String offlineDeleteChecklistItem(String name) {
    return 'Eliminación del elemento “$name”';
  }

  @override
  String offlineCheckItem(String name) {
    return 'Marca en “$name”';
  }

  @override
  String offlineUncheckItem(String name) {
    return 'Marca quitada de “$name”';
  }

  @override
  String get offlineReorderChecklist => 'Nuevo orden de la lista';

  @override
  String notifChecklistAssigned(String actor, String subject) {
    return '$actor te ha encargado “$subject”';
  }

  @override
  String get budgetPlanTitle => 'Presupuesto previsto';

  @override
  String get budgetPlanSet => 'Fijar un presupuesto';

  @override
  String get budgetPlanEdit => 'Modificar el presupuesto';

  @override
  String get budgetPlanHelp =>
      'Cuánto pensáis gastar, decidido juntos antes de salir. Se compara con los gastos a medida que llegan.';

  @override
  String get budgetPlanForGroup => 'Para el grupo';

  @override
  String get budgetPlanForPerson => 'Por persona';

  @override
  String get budgetPlanTotal => 'Total';

  @override
  String get budgetPlanByCategory => 'Por categoría';

  @override
  String get budgetPlanByCategoryHelp =>
      'Opcional. Sin total, el presupuesto es la suma de las categorías.';

  @override
  String get budgetPlanRemove => 'Quitar el presupuesto';

  @override
  String get budgetPlanErrAmount =>
      'Los importes deben ser mayores que cero, con dos decimales como máximo.';

  @override
  String get budgetPlanErrEmpty => 'Indica el total o al menos una categoría.';

  @override
  String get budgetPlanGroupNote => 'Para el grupo';

  @override
  String budgetPlanPerPersonNote(String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personas',
      one: '1 persona',
    );
    return '$amount por persona, $_temp0';
  }

  @override
  String budgetPlanGroupEquivalent(String amount, int count) {
    return '$amount para el grupo ($count personas)';
  }

  @override
  String budgetPlanPersonEquivalent(String amount) {
    return '$amount por persona';
  }

  @override
  String budgetPlanSpentOf(String spent, String planned) {
    return 'Gastado $spent de $planned';
  }

  @override
  String budgetPlanLeft(String amount) {
    return 'Quedan $amount';
  }

  @override
  String budgetPlanOver(String amount) {
    return 'Excedido en $amount';
  }

  @override
  String budgetPlanForecast(String amount) {
    return 'A este ritmo, $amount al final del viaje';
  }

  @override
  String get offlineEditBudget => 'Cambio del presupuesto';

  @override
  String notifBudgetAlmostReached(String amount) {
    return 'Los gastos han superado el 90 % del presupuesto ($amount)';
  }

  @override
  String notifBudgetExceeded(String amount) {
    return 'Los gastos han superado el presupuesto ($amount)';
  }

  @override
  String get tripSectionProposals => 'Propuestas';

  @override
  String get proposalsIntro =>
      'Preguntad al grupo y decidid juntos: cada uno vota y la elección puede convertirse en una parada.';

  @override
  String get proposalsNew => 'Nueva propuesta';

  @override
  String get proposalsEmptyTitle => 'Ninguna propuesta';

  @override
  String get proposalsEmptyBody =>
      'Propón dónde cenar, qué visitar o cómo moveros: los demás votan y la elección puede convertirse en una parada.';

  @override
  String get proposalsOpen => 'Por votar';

  @override
  String get proposalsClosed => 'Decididas';

  @override
  String proposalBy(String name) {
    return 'Propuesta de $name';
  }

  @override
  String proposalDeadline(String date) {
    return 'Se vota hasta el $date';
  }

  @override
  String get proposalExpired => 'Caducada: por cerrar';

  @override
  String get proposalMultiple => 'Varias opciones';

  @override
  String proposalVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votos',
      one: '1 voto',
      zero: 'ningún voto',
    );
    return '$_temp0';
  }

  @override
  String proposalVoters(int voters, int members) {
    return 'Han votado $voters de $members';
  }

  @override
  String get proposalAddOption => 'Añadir una opción';

  @override
  String get proposalClose => 'Cerrar';

  @override
  String get proposalCloseTitle => 'Cerrar la propuesta';

  @override
  String get proposalCloseHint =>
      'Elige la opción decidida: los demás reciben una notificación.';

  @override
  String get proposalTie => 'Empate: elige tú entre las más votadas.';

  @override
  String get proposalReopen => 'Reabrir';

  @override
  String get proposalEdit => 'Modificar';

  @override
  String get proposalDelete => 'Eliminar';

  @override
  String get proposalMoreActions => 'Más acciones';

  @override
  String proposalDeleted(String question) {
    return 'Propuesta eliminada: “$question”';
  }

  @override
  String proposalDecidedBy(String name) {
    return 'Decidida por $name';
  }

  @override
  String get proposalDecided => 'Decidida';

  @override
  String get proposalAddStop => 'Añadir como parada';

  @override
  String get proposalStopInPlan => 'En el itinerario';

  @override
  String proposalStopAdded(String name, String day) {
    return '“$name” añadida al $day';
  }

  @override
  String get proposalPickDay => '¿En qué día?';

  @override
  String get proposalRemoveOption => 'Quitar la opción';

  @override
  String get proposalEditTitle => 'Modificar la propuesta';

  @override
  String get proposalQuestion => 'Pregunta';

  @override
  String get proposalQuestionHint => 'P. ej. ¿Dónde cenamos el sábado?';

  @override
  String get proposalDay => 'Día';

  @override
  String get proposalNoDay => 'Ninguno en concreto';

  @override
  String get proposalDeadlineLabel => 'Se vota hasta el';

  @override
  String get proposalNoDeadline => 'Sin fecha límite';

  @override
  String get proposalMultipleLabel => 'Se pueden votar varias opciones';

  @override
  String get proposalOptions => 'Opciones';

  @override
  String proposalOptionHint(int n) {
    return 'Opción $n';
  }

  @override
  String get proposalPickPlace => 'Elegir un lugar';

  @override
  String get proposalErrQuestion => 'Escribe la pregunta.';

  @override
  String get proposalErrOptions => 'Se necesitan al menos dos opciones.';

  @override
  String get proposalOptionText => 'Opción';

  @override
  String get proposalOptionNote => 'Nota (opcional)';

  @override
  String proposalsBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count propuestas por votar para este día',
      one: '1 propuesta por votar para este día',
    );
    return '$_temp0';
  }

  @override
  String get proposalsBannerAction => 'Votar';

  @override
  String notifProposalAdded(String actor, String subject) {
    return '$actor propone: “$subject”';
  }

  @override
  String notifProposalClosed(String actor, String subject, String detail) {
    return '$actor ha cerrado “$subject”: $detail';
  }

  @override
  String offlineNewProposal(String question) {
    return 'Nueva propuesta “$question”';
  }

  @override
  String offlineEditProposal(String question) {
    return 'Modificación de la propuesta “$question”';
  }

  @override
  String offlineDeleteProposal(String question) {
    return 'Eliminación de la propuesta “$question”';
  }

  @override
  String offlineAddOption(String name) {
    return 'Nueva opción “$name”';
  }

  @override
  String offlineDeleteOption(String name) {
    return 'Eliminación de la opción “$name”';
  }

  @override
  String offlineVote(String question) {
    return 'Voto en “$question”';
  }

  @override
  String offlineCloseProposal(String question) {
    return 'Cierre de la propuesta “$question”';
  }

  @override
  String offlineReopenProposal(String question) {
    return 'Reapertura de la propuesta “$question”';
  }

  @override
  String get linkCopy => 'Copiar el enlace';

  @override
  String get linkShare => 'Compartir';

  @override
  String get linkCopied => 'Enlace copiado.';

  @override
  String get linkRegenerate => 'Enlace nuevo';

  @override
  String get linkRegenerateHint => 'El enlace anterior dejará de funcionar.';

  @override
  String get linkRevoke => 'Retirar el enlace';

  @override
  String get linkRevoked => 'Enlace retirado.';

  @override
  String reminderDayTitle(int minutes) {
    return 'Salida en $minutes min';
  }

  @override
  String reminderDayBody(String day, String time) {
    return '$day: salida a las $time';
  }

  @override
  String reminderDayBodyFrom(String day, String time, String place) {
    return '$day: salida a las $time desde $place';
  }

  @override
  String reminderStopTitle(int minutes, String stop) {
    return 'Sal hacia $stop en $minutes min';
  }

  @override
  String reminderStopBody(String time, String duration, String mode) {
    return 'Llegada a las $time, $duration $mode';
  }

  @override
  String get channelGroupName => 'Avisos del grupo';

  @override
  String get channelGroupDescription =>
      'Cambios, gastos y propuestas de tus compañeros de viaje';

  @override
  String get channelRemindersName => 'Recordatorios de paradas y trayectos';

  @override
  String get channelRemindersDescription =>
      'Antes de salir cada día, antes de las paradas a hora fija y en los trayectos';

  @override
  String get deviceSection => 'Notificaciones en el teléfono';

  @override
  String get deviceGroupTitle => 'Avisos del grupo';

  @override
  String get deviceGroupBody =>
      'Cambios, gastos y propuestas de tus compañeros de viaje, en cuanto ocurren, incluso con la app cerrada.';

  @override
  String get deviceSectionBrowser => 'Notificaciones en el navegador';

  @override
  String get browserGroupBody =>
      'Cambios, gastos y propuestas de tus compañeros de viaje, en cuanto ocurren, incluso con la pestaña cerrada (mientras el navegador esté abierto).';

  @override
  String get pushUnavailable =>
      'No activas en este servidor: las notificaciones quedan en la lista de la app.';

  @override
  String get pushRefused =>
      'El navegador no permite a este sitio mostrar notificaciones: se permiten en la configuración del sitio.';

  @override
  String get deviceRemindersTitle => 'Recordatorios de paradas y trayectos';

  @override
  String get deviceRemindersBody =>
      'Antes de salir cada día, antes de ponerse en camino hacia las paradas a hora fija y en los trayectos (cuándo salir, lanzadera, embarque, check-in), en los próximos 7 días.';

  @override
  String get deviceLead => 'Antelación';

  @override
  String deviceLeadMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get devicePermissionDenied =>
      'Android no permite que la app muestre notificaciones.';

  @override
  String get devicePermissionAllow => 'Permitir';

  @override
  String get deviceExactDenied =>
      'Sin el permiso de horas exactas, los recordatorios pueden llegar con unos minutos de retraso.';

  @override
  String get deviceExactAllow => 'Horas exactas';

  @override
  String get tripSectionToday => 'Hoy';

  @override
  String get tripsInProgress => 'En curso';

  @override
  String todayHeading(String date) {
    return 'Hoy, $date';
  }

  @override
  String get todayNotInProgressTitle => 'El viaje no está en curso';

  @override
  String get todayNotInProgressBody =>
      'Esta vista sirve durante el viaje, en sus fechas.';

  @override
  String get todayFreeTitle => 'Día libre';

  @override
  String get todayFreeBody => 'Hoy no hay paradas previstas.';

  @override
  String get todayFinishedTitle => 'Paradas de hoy terminadas';

  @override
  String todayFinishedBody(String name) {
    return 'La última era $name.';
  }

  @override
  String get todayYouAreAt => 'Estáis aquí';

  @override
  String todayUntil(String time) {
    return 'hasta las $time';
  }

  @override
  String get todayFirstStop => 'Primera parada';

  @override
  String get todayNextStop => 'Próxima parada';

  @override
  String todayLeaveAt(String time) {
    return 'Salid a las $time';
  }

  @override
  String todayArriveAt(String time) {
    return 'llegada a las $time';
  }

  @override
  String todayLeaveIn(String duration) {
    return 'dentro de $duration';
  }

  @override
  String get todayLeaveNowHint => 'es hora de salir';

  @override
  String todayLeaveLate(String duration) {
    return 'ya $duration de retraso';
  }

  @override
  String get todayNavigate => 'Navegar';

  @override
  String get todayLeavingNow => 'Salimos ahora';

  @override
  String get todayLate => 'Vamos con retraso';

  @override
  String todayLateBy(int minutes) {
    return '+$minutes min';
  }

  @override
  String get todayLateOther => 'Otro…';

  @override
  String get todayLateDialogTitle => '¿Cuánto retraso lleváis?';

  @override
  String get todayLateDialogLabel => 'Minutos de retraso';

  @override
  String get todayOnTime => 'Vamos en hora';

  @override
  String get todayDelayUpdated => 'Horarios actualizados para todo el grupo.';

  @override
  String get todayRest => 'El día';

  @override
  String get todayOpenPlan => 'Programa';

  @override
  String todayBackAt(String place, String time) {
    return 'Vuelta a $place a las $time';
  }

  @override
  String delayLate(String duration) {
    return 'Con $duration de retraso';
  }

  @override
  String delayEarly(String duration) {
    return 'Con $duration de adelanto';
  }

  @override
  String delayHint(String stop) {
    return 'Horarios movidos para todo el grupo desde $stop.';
  }

  @override
  String get navigateFailed => 'No hay ninguna app para las indicaciones.';

  @override
  String offlineDelaySet(String duration) {
    return 'Retraso de $duration';
  }

  @override
  String get offlineDelayCleared => 'En hora';

  @override
  String get historyTitle => 'Historial';

  @override
  String get historyAll => 'Cambios';

  @override
  String get historyDeletedStops => 'Paradas eliminadas';

  @override
  String get historyYou => 'Tú';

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
      'Aún no hay cambios: aquí se ve quién cambia el viaje, qué y cuándo.';

  @override
  String get historyDeletedIntro =>
      'Una parada eliminada se puede recuperar durante 30 días, con votos, gastos, documentos y fotos.';

  @override
  String get historyDeletedEmpty =>
      'Ninguna parada eliminada en los últimos 30 días.';

  @override
  String get historyRestore => 'Recuperar';

  @override
  String get historyRestoreWhere => '¿En qué día?';

  @override
  String get historyRestoreOffline =>
      'Para recuperar una parada hace falta conexión.';

  @override
  String get historyDayGone => 'Su día ya no existe';

  @override
  String historyDeletedBy(String who, String when) {
    return 'Eliminada por $who, $when';
  }

  @override
  String historyDeletedByYou(String when) {
    return 'Eliminada por ti, $when';
  }

  @override
  String historyDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Se puede recuperar $days días más',
      one: 'Se puede recuperar un día más',
    );
    return '$_temp0';
  }

  @override
  String stopRestored(String name) {
    return '“$name” vuelve a estar en el programa.';
  }

  @override
  String get commonUndo => 'Deshacer';

  @override
  String get historyTrip => 'Datos del viaje modificados';

  @override
  String get historyJourneyDefaults =>
      'Márgenes de los desplazamientos modificados';

  @override
  String get historyOther => 'Viaje modificado';

  @override
  String historyMember(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Participante añadido',
      'deleted': 'Participante quitado',
      'left': 'Salida del viaje',
      'other': 'Rol cambiado',
    });
    return '$_temp0';
  }

  @override
  String historyProposal(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Propuesta añadida',
      'deleted': 'Propuesta eliminada',
      'other': 'Propuesta modificada',
    });
    return '$_temp0';
  }

  @override
  String historyDay(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'reordered': 'Orden de las paradas cambiado',
      'swapped': 'Días intercambiados',
      'other': 'Día modificado',
    });
    return '$_temp0';
  }

  @override
  String historyStop(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Parada añadida',
      'deleted': 'Parada eliminada',
      'restored': 'Parada recuperada',
      'moved': 'Parada movida a otro día',
      'other': 'Parada modificada',
    });
    return '$_temp0';
  }

  @override
  String historyLodging(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Alojamiento añadido',
      'deleted': 'Alojamiento eliminado',
      'other': 'Alojamiento modificado',
    });
    return '$_temp0';
  }

  @override
  String historyJourney(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Desplazamiento añadido',
      'deleted': 'Desplazamiento eliminado',
      'other': 'Desplazamiento modificado',
    });
    return '$_temp0';
  }

  @override
  String historyExpense(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Gasto añadido',
      'deleted': 'Gasto eliminado',
      'other': 'Gasto modificado',
    });
    return '$_temp0';
  }

  @override
  String historyAttachment(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Documento añadido',
      'deleted': 'Documento eliminado',
      'other': 'Documento modificado',
    });
    return '$_temp0';
  }

  @override
  String historyChecklist(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': 'Elemento añadido a las listas',
      'deleted': 'Elemento quitado de las listas',
      'other': 'Elemento de las listas modificado',
    });
    return '$_temp0';
  }

  @override
  String historyChecklistMany(int count, String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'added': '$count elementos añadidos a las listas',
      'other': '$count elementos de las listas modificados',
    });
    return '$_temp0';
  }

  @override
  String historyBudget(String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'deleted': 'Presupuesto previsto quitado',
      'other': 'Presupuesto previsto modificado',
    });
    return '$_temp0';
  }

  @override
  String get tripMenuTransfers => 'Desplazamientos';

  @override
  String get transfersIntro =>
      'Desplazamientos puerta a puerta: del alojamiento (o de casa) a la llegada, con taxis, vuelos, trenes, coches y aparcamientos. En el programa cada desplazamiento está entre las paradas de su día.';

  @override
  String get transfersNone => 'Aún no hay desplazamientos';

  @override
  String get transfersAdd => 'Añadir desplazamiento';

  @override
  String get transferNew => 'Nuevo desplazamiento';

  @override
  String get transferEdit => 'Editar desplazamiento';

  @override
  String get transferFrom => 'Salida desde';

  @override
  String get transferTo => 'Llegada a';

  @override
  String get transferPickPlace => 'Elige el lugar';

  @override
  String get transferPickPlaceHint => 'Estación, aeropuerto, puerto…';

  @override
  String get transferWhereFrom => '¿Desde dónde se sale?';

  @override
  String get transferWhereTo => '¿Adónde se llega?';

  @override
  String get transferDepartureDay => 'Día de salida';

  @override
  String get transferDepartureTime => 'Hora de salida';

  @override
  String get transferArrivalDay => 'Día de llegada';

  @override
  String get transferArrivalTime => 'Hora de llegada';

  @override
  String get transferLocalTimes =>
      'Horas locales de cada lugar, como en el billete: la zona horaria se deduce de la posición.';

  @override
  String get transferCarrier => 'Compañía';

  @override
  String get transferNumber => 'Número';

  @override
  String get transferBookingCode => 'Código de reserva';

  @override
  String get transferSeats => 'Asientos';

  @override
  String get transferNotes => 'Notas';

  @override
  String get transferPassengers => 'Quién viaja';

  @override
  String get transferPlacesRequired =>
      'Elige desde dónde se sale y adónde se llega.';

  @override
  String transferRemoved(String name) {
    return '“$name” eliminado de los desplazamientos.';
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
  String get transferLocalTime => 'horas locales';

  @override
  String transferArrivesAt(String time) {
    return 'Llega a las $time';
  }

  @override
  String get transferDepartureLabel => 'Salida';

  @override
  String get transferArrivalLabel => 'Llegada';

  @override
  String transferBeThereBy(String time) {
    return 'Estar allí antes de las $time';
  }

  @override
  String transferLate(String duration) {
    return 'Se llega $duration después de la hora aconsejada para el desplazamiento';
  }

  @override
  String transferBooking(String code) {
    return 'Reserva $code';
  }

  @override
  String transferSeatsValue(String seats) {
    return 'Asientos $seats';
  }

  @override
  String transferTravellers(String names) {
    return 'Viajan: $names';
  }

  @override
  String dayStartsAfterArrival(String time) {
    return 'Se empieza a las $time, después de llegar';
  }

  @override
  String get anchorTransfer => 'Llegada del desplazamiento';

  @override
  String docLinkTransfer(String name) {
    return 'Tramo: $name';
  }

  @override
  String offlineEditTransfer(String from, String to) {
    return 'Desplazamiento $from – $to modificado';
  }

  @override
  String get todayTransfers => 'Desplazamientos de hoy';

  @override
  String todayTransferDirections(String place) {
    return 'Indicaciones a $place';
  }

  @override
  String get placesImport => 'Importar lugares';

  @override
  String get placesImportFromFile => 'Importar desde un archivo';

  @override
  String get placesImportOffline => 'Necesitas conexión para importar lugares.';

  @override
  String get placesImportReading => 'Leyendo el archivo…';

  @override
  String placesImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lugares en el archivo',
      one: '1 lugar en el archivo',
    );
    return '$_temp0';
  }

  @override
  String placesImportSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos ignorados: sin nombre o no son puntos.',
      one: '1 elemento ignorado: sin nombre o no es un punto.',
    );
    return '$_temp0';
  }

  @override
  String get placesImportGeocodingUnavailable =>
      'La búsqueda de lugares no responde: los lugares sin posición no se pueden importar ahora.';

  @override
  String get placesImportGeocodingLimit =>
      'Solo se han buscado por nombre los primeros 50 lugares sin posición.';

  @override
  String get placesImportToCheckHint =>
      '\"Por revisar\": posición encontrada buscando el nombre, compruébala después de importar.';

  @override
  String get placesImportStatusNew => 'Nuevo';

  @override
  String get placesImportStatusSaved => 'Ya guardado';

  @override
  String get placesImportStatusRepeated => 'Repetido en el archivo';

  @override
  String get placesImportStatusToCheck => 'Por revisar';

  @override
  String get placesImportStatusNoLocation => 'Sin posición';

  @override
  String get placesImportCollection => 'Colección';

  @override
  String get placesImportNewCollection => 'Nueva colección';

  @override
  String get placesImportCollectionName => 'Nombre de la nueva colección';

  @override
  String get placesImportTags => 'Etiquetas para añadir (separadas por comas)';

  @override
  String get placesImportGroupsHint =>
      'Las carpetas del archivo se convierten en etiquetas.';

  @override
  String get placesImportAll => 'Todos';

  @override
  String get placesImportNone => 'Ninguno';

  @override
  String placesImportButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Importar $count lugares',
      one: 'Importar 1 lugar',
      zero: 'Importar',
    );
    return '$_temp0';
  }

  @override
  String placesImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lugares importados.',
      one: '1 lugar importado.',
    );
    return '$_temp0';
  }

  @override
  String get stopVisited => 'Estuvimos aquí';

  @override
  String get stopVisitedUndo => 'Quitar “estuvimos aquí”';

  @override
  String get stopVisitedHint => 'La marca vale para todo el grupo.';

  @override
  String stopVisitedBy(String name, String when) {
    return 'Marcado por $name, $when';
  }

  @override
  String get stopVisitedViewer =>
      'Quien edita el viaje marca las paradas en las que habéis estado.';

  @override
  String get stopReviews => 'Votos y comentarios';

  @override
  String get reviewYours => 'Tu voto';

  @override
  String reviewStars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estrellas',
      one: '1 estrella',
    );
    return '$_temp0';
  }

  @override
  String get reviewComment => 'Una frase (opcional)';

  @override
  String get reviewRemove => 'Quitar el voto';

  @override
  String get reviewGroup => 'Votos del grupo';

  @override
  String get reviewNone => 'Nadie ha votado esta parada todavía.';

  @override
  String get reviewErrRating => 'Elige de 1 a 5 estrellas.';

  @override
  String get reviewSaved => 'Voto guardado';

  @override
  String ratingSummary(String average, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votos',
      one: '1 voto',
    );
    return '$average de 5 · $_temp0';
  }

  @override
  String get diaryTitle => 'Diario';

  @override
  String get diaryWrite => 'Escribir en el diario';

  @override
  String get diaryEmpty => 'Nada todavía: ¿qué tal fue?';

  @override
  String get diaryNew => 'Nueva entrada del diario';

  @override
  String get diaryEdit => 'Editar la entrada';

  @override
  String get diaryText => '¿Qué tal fue?';

  @override
  String get diaryDelete => 'Eliminar la entrada';

  @override
  String get diaryDeleted => 'Entrada del diario eliminada';

  @override
  String get diaryErrText => 'Escribe algo.';

  @override
  String get diaryEdited => 'editada';

  @override
  String get diaryEntryActions => 'Acciones de la entrada';

  @override
  String placeVisitedIn(String when, String trip) {
    return 'Ya estuvisteis: $when, $trip';
  }

  @override
  String placeVisitedMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: ' y otros $count viajes',
      one: ' y otro viaje',
    );
    return '$_temp0';
  }

  @override
  String notifDiaryAdded(String actor, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ha escrito $count entradas en el diario',
      one: 'ha escrito en el diario',
    );
    return '$actor $_temp0';
  }

  @override
  String offlineVisitStop(String name) {
    return '“$name”: estuvimos aquí';
  }

  @override
  String offlineUnvisitStop(String name) {
    return '“$name”: marca quitada';
  }

  @override
  String offlineReviewStop(String name) {
    return 'Voto a “$name”';
  }

  @override
  String offlineDeleteReview(String name) {
    return 'Voto quitado de “$name”';
  }

  @override
  String get offlineNewDiaryEntry => 'Nueva entrada del diario';

  @override
  String get offlineEditDiaryEntry => 'Entrada del diario editada';

  @override
  String get offlineDeleteDiaryEntry => 'Entrada del diario eliminada';

  @override
  String get widgetSignedOut => 'Inicia sesión para ver tus viajes';

  @override
  String get widgetOpenApp => 'Toca para abrir la app';

  @override
  String get widgetNextTrip => 'Próximo viaje';

  @override
  String get widgetTomorrow => 'mañana';

  @override
  String widgetInDays(int days) {
    return 'dentro de $days días';
  }

  @override
  String get widgetNoTrips => 'Ningún viaje previsto';

  @override
  String widgetThen(String name) {
    return 'Luego $name';
  }

  @override
  String get widgetTimeDeparts => 'sale';

  @override
  String get widgetTimeUntil => 'hasta las';

  @override
  String get widgetTimeLeave => 'salida';

  @override
  String get widgetTimeArrive => 'llegada';

  @override
  String get nearbyTitle => 'Cerca de aquí';

  @override
  String nearbyAround(String name) {
    return 'Alrededor de $name';
  }

  @override
  String nearbyAroundAt(String name, String date, String time) {
    return 'Alrededor de $name, $date a las $time';
  }

  @override
  String get nearbyMyPosition => 'Mi ubicación';

  @override
  String get nearbyMyPositionNow => 'A tu alrededor, ahora';

  @override
  String get nearbyLocating => 'Buscando tu ubicación…';

  @override
  String get nearbyLocationDenied =>
      'Sin permiso de ubicación solo se puede buscar alrededor de las paradas y los alojamientos.';

  @override
  String get nearbyLocationOff =>
      'La ubicación del dispositivo está desactivada.';

  @override
  String get nearbyLocationFailed => 'No se pudo encontrar tu ubicación.';

  @override
  String get nearbyLocationNote =>
      'La ubicación se lee una sola vez para esta búsqueda: no se guarda ni se comparte.';

  @override
  String get nearbyOnlyOpen => 'Solo abiertos';

  @override
  String get nearbyOffline =>
      'Estás sin conexión: buscar lugares cercanos requiere conexión.';

  @override
  String nearbyNone(String distance) {
    return 'Nada de este tipo a menos de $distance.';
  }

  @override
  String get nearbyNoneOpen =>
      'Ningún lugar consta como abierto: el horario solo se conoce para algunos lugares. Prueba sin el filtro.';

  @override
  String nearbyWalk(String distance, String minutes) {
    return '$distance · $minutes min a pie';
  }

  @override
  String get nearbyOpen => 'Abierto';

  @override
  String nearbyOpenUntil(String time) {
    return 'Abierto hasta las $time';
  }

  @override
  String nearbyOpensAt(String time) {
    return 'Abre a las $time';
  }

  @override
  String get nearbyClosed => 'Cerrado';

  @override
  String get nearbyClosedToday => 'Cerrado todo el día';

  @override
  String get nearbyHoursUnknown => 'Horario desconocido';

  @override
  String get nearbyAddStop => 'Añadir como parada';

  @override
  String nearbyAddStopAfter(String name) {
    return 'Añadir después de “$name”';
  }

  @override
  String get nearbySave => 'Guardar en lugares';

  @override
  String nearbySaved(String name) {
    return '“$name” guardado en tus lugares.';
  }

  @override
  String nearbyStopAdded(String name) {
    return '“$name” añadido al día.';
  }

  @override
  String get nearbyMore => 'Más acciones';

  @override
  String get nearbyCatRestaurants => 'Restaurantes';

  @override
  String get nearbyCatCafes => 'Bares y cafés';

  @override
  String get nearbyCatIceCream => 'Heladerías';

  @override
  String get nearbyCatSupermarkets => 'Supermercados';

  @override
  String get nearbyCatPharmacies => 'Farmacias';

  @override
  String get nearbyCatToilets => 'Baños públicos';

  @override
  String get nearbyCatAtms => 'Cajeros';

  @override
  String get nearbyCatTransit => 'Paradas de transporte';

  @override
  String get nearbyCatParking => 'Aparcamientos';

  @override
  String get nearbyCatSights => 'Museos y atracciones';

  @override
  String get nearbyUnnamedToilet => 'Baño público';

  @override
  String get nearbyUnnamedAtm => 'Cajero';

  @override
  String get nearbyUnnamedParking => 'Aparcamiento';

  @override
  String get nearbyUnnamed => 'Sin nombre';

  @override
  String weatherRainFrom(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lluvia desde las $time en $count paradas al aire libre',
      one: 'Lluvia desde las $time en la parada al aire libre',
    );
    return '$_temp0';
  }

  @override
  String stopRain(int percent, String time) {
    return 'Lluvia $percent% desde las $time';
  }

  @override
  String get stopOutdoor => 'Al aire libre';

  @override
  String get stopOutdoorHint =>
      'Sirve para los avisos de lluvia. Parques y miradores ya lo son.';

  @override
  String get rainSheetTitle => 'Lluvia prevista';

  @override
  String get rainSheetStops => 'Paradas al aire libre bajo la lluvia';

  @override
  String get rainSheetDryDays => 'Días cercanos sin lluvia';

  @override
  String get rainSheetNoDryDays =>
      'El pronóstico no tiene días cercanos sin lluvia. Puedes mover las paradas una a una desde su menú.';

  @override
  String rainSheetSource(String source) {
    return 'Pronóstico por horas en las horas de la visita, de $source';
  }

  @override
  String get daySwap => 'Intercambiar con otro día';

  @override
  String get daySwapChoose => '¿Con qué día?';

  @override
  String get daySwapTitle => '¿Intercambiar los días?';

  @override
  String daySwapBody(String from, String to) {
    return 'El programa de $from pasa a $to y viceversa: paradas, título, notas y hora de salida. Alojamientos, traslados, diario y gastos se quedan en su fecha.';
  }

  @override
  String daySwapFixedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count paradas tienen hora fija (¿reservas?): comprueba que valgan también el otro día.',
      one: 'Una parada tiene hora fija (¿una reserva?): comprueba que valga también el otro día.',
    );
    return '$_temp0';
  }

  @override
  String get daySwapConfirm => 'Intercambiar';

  @override
  String get daySwapDone => 'Días intercambiados';

  @override
  String get daySwapEmpty => 'Día libre';

  @override
  String get notifRainToday => 'hoy';

  @override
  String get notifRainTomorrow => 'mañana';

  @override
  String notifRainExpected(String when, String time, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paradas al aire libre',
      one: '1 parada al aire libre',
    );
    return 'Lluvia prevista $when desde las $time: $_temp0';
  }

  @override
  String get calendarFeedTitle => 'Suscripción de calendario';

  @override
  String get calendarFeedButton => 'Suscripción de calendario';

  @override
  String get calendarFeedAccountLabel => 'Calendario';

  @override
  String get calendarFeedExportHint =>
      'Todos tus viajes, actualizados solos cuando cambia el programa';

  @override
  String get calendarFeedIntro =>
      'Un enlace personal para añadir una vez al calendario del móvil o del ordenador: tus viajes aparecen allí y se actualizan solos cuando cambia el programa.';

  @override
  String get calendarFeedCreate => 'Crear el enlace';

  @override
  String get calendarFeedGoogle => 'Añadir a Google Calendar';

  @override
  String get calendarFeedOpen => 'Abrir en el calendario';

  @override
  String get calendarFeedHowTitle => 'Cómo se añade';

  @override
  String get calendarFeedHowGoogle =>
      'Google Calendar: desde el ordenador, Otros calendarios > + > Desde URL, y pega el enlace. Desde la app de Android no se puede añadir, pero luego el calendario aparece también allí. Google lo actualiza cada pocas horas.';

  @override
  String get calendarFeedHowApple =>
      'Calendario de Apple: en el Mac Archivo > Nueva suscripción a calendario; en el iPhone Ajustes > Calendario > Cuentas > Añadir cuenta > Otra > Añadir calendario suscrito.';

  @override
  String get calendarFeedHowOther =>
      'Outlook: Agregar calendario > Suscribirse desde la web. Thunderbird: Nuevo calendario > En la red, formato iCalendar.';

  @override
  String get calendarFeedPrivacy =>
      'Quien tenga el enlace ve tus viajes sin iniciar sesión: guárdalo para ti y, si acaba en malas manos, crea un enlace nuevo. Deja de actualizarse si la cuenta se bloquea o si no entras en la app durante tres meses.';

  @override
  String get calendarFeedRegenerateConfirm =>
      '¿Crear un enlace nuevo? El anterior deja de funcionar: tendrás que sustituirlo en cada calendario en el que lo añadiste.';

  @override
  String get calendarFeedRevokeConfirm =>
      '¿Retirar el enlace? Los calendarios en los que lo añadiste dejarán de actualizarse.';

  @override
  String get calendarFeedOffline =>
      'Para gestionar la suscripción de calendario hace falta conexión.';

  @override
  String get calendarFeedLoadFailed =>
      'No se ha podido leer la suscripción de calendario.';

  @override
  String get templatesTitle => 'Listas plantilla';

  @override
  String get templatesAccountLabel => 'Plantillas';

  @override
  String get templatesManageButton => 'Gestionar las listas plantilla';

  @override
  String get templatesUse => 'Usar una lista plantilla';

  @override
  String get templatesSaveAs => 'Guardar como lista plantilla';

  @override
  String get templatesUseHint =>
      'Los elementos que ya están en las listas no se repiten.';

  @override
  String get templatesEmpty =>
      'Aún no tienes listas plantilla. Desde las listas de un viaje elige «Guardar como lista plantilla» o crea una nueva.';

  @override
  String get templatesIntro =>
      'Listas de tareas y de maleta para reutilizar: «Fin de semana en la ciudad», «Montaña», «Vuelo con equipaje de mano»… Solo las ves tú.';

  @override
  String templatesTodoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tareas',
      one: '1 tarea',
    );
    return '$_temp0';
  }

  @override
  String templatesPackingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cosas para la maleta',
      one: '1 cosa para la maleta',
    );
    return '$_temp0';
  }

  @override
  String get templatesAllPresent => 'ya están todas en las listas';

  @override
  String templatesApplied(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Añadidos $count elementos de «$name»',
      one: 'Añadido 1 elemento de «$name»',
    );
    return '$_temp0';
  }

  @override
  String templatesNothingToAdd(String name) {
    return 'Los elementos de «$name» ya están todos en las listas.';
  }

  @override
  String get templatesName => 'Nombre';

  @override
  String get templatesSaveLists => 'Listas que guardar';

  @override
  String get templatesSaveNote =>
      'Se guardan los elementos con sus notas y «para cada uno». Las fechas límite pasan a ser días antes de la salida; los encargados y las marcas se quedan en el viaje.';

  @override
  String get templatesReplace => 'Sustituir';

  @override
  String get templatesReplaceHint =>
      'Ya tienes una lista plantilla con este nombre: se sustituirá.';

  @override
  String templatesSaved(String name) {
    return 'Lista plantilla «$name» guardada';
  }

  @override
  String get templatesNew => 'Nueva plantilla';

  @override
  String get templatesEdit => 'Editar plantilla';

  @override
  String get templatesDelete => 'Eliminar la lista plantilla';

  @override
  String templatesDeleteConfirm(String name) {
    return '¿Eliminar la lista plantilla «$name»? Los viajes en los que la usaste no cambian.';
  }

  @override
  String templatesDeleted(String name) {
    return 'Lista plantilla «$name» eliminada';
  }

  @override
  String get templatesAddItem => 'Añadir un elemento';

  @override
  String get templatesNoItems => 'Ningún elemento';

  @override
  String get templatesDueDays => 'Fecha límite: días antes de la salida';

  @override
  String get templatesDueDaysHint =>
      'Vacío: sin fecha límite. 0: el día de la salida. Negativo: durante el viaje.';

  @override
  String templatesDueBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Vence $days días antes de la salida',
      one: 'Vence 1 día antes de la salida',
      zero: 'Vence el día de la salida',
    );
    return '$_temp0';
  }

  @override
  String templatesDueAfter(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Vence $days días después de la salida',
      one: 'Vence 1 día después de la salida',
    );
    return '$_temp0';
  }

  @override
  String get templatesErrName => 'Escribe el nombre de la lista plantilla.';

  @override
  String get templatesErrItems => 'Añade al menos un elemento.';

  @override
  String get templatesErrLists => 'Elige al menos una lista con elementos.';

  @override
  String get templatesErrDays => 'Indica un número de días de -60 a 365.';

  @override
  String get templatesLoadFailed =>
      'No se han podido cargar las listas plantilla.';

  @override
  String offlineAddChecklistItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos de una lista plantilla',
      one: '1 elemento de una lista plantilla',
      zero: 'Lista plantilla (ningún elemento nuevo)',
    );
    return '$_temp0';
  }

  @override
  String get statusTitle => 'Estado del sistema';

  @override
  String get statusRecheck => 'Volver a comprobar';

  @override
  String get statusAllGood => 'Todo funciona';

  @override
  String get statusUnavailable => 'Estado del sistema no disponible';

  @override
  String get statusUsersCardHint =>
      'Servicios, espacio en disco, copias y tareas periódicas';

  @override
  String get statusYes => 'Sí';

  @override
  String get statusNo => 'No';

  @override
  String statusProblems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count problemas',
      one: '1 problema',
    );
    return '$_temp0';
  }

  @override
  String statusWarnings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count avisos',
      one: '1 aviso',
    );
    return '$_temp0';
  }

  @override
  String statusCheckedAt(String time) {
    return 'Comprobado a las $time';
  }

  @override
  String statusLatency(int ms) {
    return '$ms ms';
  }

  @override
  String statusGroup(String group) {
    String _temp0 = intl.Intl.selectLogic(group, {
      'server': 'Servidor',
      'access': 'Acceso',
      'services': 'Servicios',
      'jobs': 'Tareas periódicas',
      'other': '$group',
    });
    return '$_temp0';
  }

  @override
  String statusItem(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'api': 'API de Travel Planner',
      'database': 'Base de datos',
      'storage': 'Espacio para archivos',
      'databaseBackup': 'Copia de la base de datos',
      'backup': 'Copia de los adjuntos',
      'accessBackup': 'Copia del acceso',
      'authelia': 'Authelia (acceso)',
      'lldap': 'lldap (usuarios y grupos)',
      'users': 'Cuentas',
      'valhalla': 'Rutas (Valhalla)',
      'otp': 'Transporte público (OpenTripPlanner)',
      'photon': 'Búsqueda de lugares (Photon)',
      'photonFallback': 'Búsqueda de reserva (Photon)',
      'overpass': 'Cerca de aquí (Overpass)',
      'weather': 'Tiempo (Open-Meteo)',
      'exchangeRates': 'Tipos de cambio (BCE)',
      'immich': 'Fotos (Immich)',
      'rainJob': 'Avisos de lluvia',
      'folderJob': 'Carpetas y fotos de los viajes',
      'ratesJob': 'Descarga de tipos de cambio',
      'debtJob': 'Recordatorios de cuentas',
      'cleanupJob': 'Limpieza de datos antiguos',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String statusState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'working': 'Funciona',
      'disabled': 'Desactivado',
      'notConfigured': 'Sin configurar',
      'unreachable': 'No disponible',
      'timeout': 'Sin respuesta a tiempo',
      'httpError': 'Responde con un error',
      'slow': 'Responde despacio',
      'issuerMismatch': 'El emisor no coincide con la dirección configurada: el acceso no funciona',
      'linkOnly': 'No comprobado: solo se conoce el enlace a su página',
      'pendingMigrations': 'Actualizaciones de la base de datos pendientes',
      'diskLow': 'Casi sin espacio',
      'diskCritical': 'Sin espacio o casi: las subidas pueden fallar',
      'spaceUnknown': 'No se puede leer el espacio libre',
      'backupOld': 'La última copia es antigua',
      'backupMissing': 'No hay copias',
      'backupFailed': 'La última copia ha fallado',
      'integrityFailed':
          'La comprobación de integridad de la base de datos encontró errores',
      'integrityOld': 'La última comprobación de integridad es antigua',
      'notRunYet': 'Aún no se ha ejecutado desde el inicio',
      'jobLate': 'Parado: no se ejecuta desde hace demasiado',
      'jobFailed': 'La última ejecución tuvo errores',
      'other': 'Estado desconocido',
    });
    return '$_temp0';
  }

  @override
  String statusFact(String key) {
    String _temp0 = intl.Intl.selectLogic(key, {
      'version': 'Versión',
      'commit': 'Commit',
      'environment': 'Entorno',
      'startedAt': 'Iniciada',
      'runtime': 'Runtime',
      'memory': 'Memoria en uso',
      'postgres': 'PostgreSQL',
      'postgis': 'PostGIS',
      'databaseSize': 'Tamaño',
      'lastMigration': 'Última migración',
      'pendingMigrations': 'Migraciones pendientes',
      'free': 'Espacio libre',
      'total': 'Espacio total',
      'files': 'Archivos de los viajes',
      'filesSize': 'Espacio de los archivos',
      'lastBackup': 'Última copia',
      'backupSize': 'Tamaño de la última',
      'backups': 'Copias guardadas',
      'lastCheck': 'Última comprobación de integridad',
      'url': 'Dirección',
      'accounts': 'Cuentas',
      'blocked': 'Bloqueadas',
      'recentLogins': 'Entraron en los últimos 30 días',
      'sessions': 'Sesiones abiertas',
      'rainAlerts': 'Avisos de lluvia',
      'lastRates': 'Tipos más recientes',
      'serviceUser': 'Usuario de servicio',
      'serviceUserAdmin': 'Usuario de servicio administrador',
      'interval': 'Intervalo',
      'lastRun': 'Última ejecución',
      'lastSuccess': 'Última ejecución correcta',
      'alertsSent': 'Avisos enviados en la última',
      'tripsChecked': 'Viajes comprobados',
      'ratesDays': 'Días de tipos descargados',
      'failures': 'Fallidos',
      'queue': 'Viajes en cola',
      'remindersSent': 'Recordatorios enviados en la última vuelta',
      'rowsDeleted': 'Filas borradas en la última vuelta',
      'other': '$key',
    });
    return '$_temp0';
  }

  @override
  String get accountDataLabel => 'Tus datos';

  @override
  String get accountExportButton => 'Exportar mis datos';

  @override
  String get accountExportTitle => 'Exportar mis datos';

  @override
  String get accountExportBody =>
      'Un archivo ZIP con tu perfil, los lugares guardados, las listas modelo, las notificaciones y los viajes en los que participas (días, paradas, gastos, listas, diario), en archivos JSON legibles. También incluye los tickets, documentos y fotos originales que subiste. Con muchas fotos el archivo es grande y la descarga puede tardar unos minutos.';

  @override
  String get accountExportDownload => 'Descargar';

  @override
  String get accountDeleteButton => 'Eliminar la cuenta';

  @override
  String get accountDeleteTitle => '¿Eliminar la cuenta?';

  @override
  String accountDeleteTitleOf(String name) {
    return '¿Eliminar la cuenta de $name?';
  }

  @override
  String get accountDeleteIntroSelf =>
      'La eliminación no se puede deshacer. Si los necesitas, exporta antes tus datos.';

  @override
  String accountDeleteIntroAdmin(String name, String email) {
    return 'Cuenta $email. La eliminación no se puede deshacer: si hace falta, $name puede exportar antes sus datos desde la página Cuenta.';
  }

  @override
  String get accountDeleteTripsDeleted =>
      'Viajes eliminados (no hay otros participantes)';

  @override
  String get accountDeleteTripsHandOver =>
      'Viajes que pasan a otro propietario';

  @override
  String accountDeleteNewOwner(String name) {
    return 'a $name';
  }

  @override
  String get accountDeleteTripsLeft => 'Viajes compartidos que se dejan';

  @override
  String get accountDeleteSharedData =>
      'En los viajes compartidos los gastos, documentos, listas y propuestas se quedan con el grupo, con el nombre «Cuenta eliminada». El diario y las valoraciones de las paradas se eliminan.';

  @override
  String get accountDeleteBalances =>
      'Saldos aún abiertos: mejor cerrarlos antes, después solo los demás podrán marcarlos como pagados';

  @override
  String accountDeletePhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'las $count fotos subidas',
      one: 'la foto subida',
    );
    return 'Eliminar también $_temp0 a los viajes compartidos';
  }

  @override
  String get accountDeletePhotosKept =>
      'Si no las eliminas se quedan en el álbum del viaje, sin el nombre de quien las subió.';

  @override
  String get accountDeletePhotosTrash =>
      'Van a la papelera de Immich, que se vacía sola después de unos días.';

  @override
  String get accountDeleteAlsoTitle => 'También se eliminan';

  @override
  String accountDeleteAlso(int places) {
    String _temp0 = intl.Intl.pluralLogic(
      places,
      locale: localeName,
      other: 'Los $places lugares guardados, las listas modelo',
      one: 'El lugar guardado, las listas modelo',
      zero: 'Las listas modelo',
    );
    return '$_temp0, las notificaciones y las sesiones abiertas en todos los dispositivos.';
  }

  @override
  String get accountDeleteLldapSelf =>
      'El usuario de Authelia no se elimina: al volver a entrar encontrarías una cuenta vacía. Para quitar también el acceso, pídeselo al administrador.';

  @override
  String accountDeleteLldapAdmin(String group) {
    return 'El usuario sigue en lldap: para quitar también el acceso, sácalo del grupo $group (Gestionar usuarios); si no, al volver a entrar encontrará una cuenta vacía.';
  }

  @override
  String get accountDeleteLldapBlocked =>
      'La cuenta está bloqueada y sigue bloqueada: con el mismo usuario de Authelia ya no se podrá entrar, ni siquiera con una cuenta nueva. Para readmitir a la persona hace falta un nuevo usuario en lldap.';

  @override
  String accountDeleteConfirm(String name) {
    return 'Para confirmar escribe «$name»';
  }

  @override
  String get accountDeleteOffline =>
      'Para eliminar la cuenta hace falta conexión.';

  @override
  String accountDeleted(String name) {
    return 'Cuenta de $name eliminada.';
  }

  @override
  String get accountDeletedName => 'Cuenta eliminada';

  @override
  String get debtRemindersTitle => 'Recordatorios de cuentas';

  @override
  String get debtRemindersHint => 'Hasta que tus cuentas cuadren';

  @override
  String get debtRemindersOff => 'Nunca';

  @override
  String debtRemindersEvery(int days) {
    return 'Cada $days días';
  }

  @override
  String get offlineEditDebtReminders => 'Recordatorios de cuentas';

  @override
  String notifDebtYouOwe(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'debes $amount a $count personas',
      one: 'debes $amount a $name',
    );
    return 'Cuentas pendientes: $_temp0';
  }

  @override
  String notifDebtOwedToYou(String name, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personas te deben $amount',
      one: '$name te debe $amount',
    );
    return 'Cuentas pendientes: $_temp0';
  }

  @override
  String get legKindFlight => 'Vuelo';

  @override
  String get legKindTrain => 'Tren';

  @override
  String get legKindBus => 'Autobús';

  @override
  String get legKindFerry => 'Ferry';

  @override
  String get legKindWalk => 'A pie';

  @override
  String get legKindCar => 'Coche';

  @override
  String get legKindTaxi => 'Taxi';

  @override
  String get legKindTransit => 'Transporte público';

  @override
  String get legKindBike => 'Bici';

  @override
  String get legKindLift => 'Nos llevan';

  @override
  String get legKindParkingDrop => 'Dejar el coche en el aparcamiento';

  @override
  String get legKindParkingPickup => 'Recoger el coche';

  @override
  String get legKindRentalPickup => 'Recogida del coche de alquiler';

  @override
  String get legKindRentalReturn => 'Devolución del coche de alquiler';

  @override
  String get legKindSecurity => 'Control de seguridad';

  @override
  String get legKindBaggageClaim => 'Recogida de equipaje';

  @override
  String get legKindOther => 'Otra parada';

  @override
  String get legFamilyTicketed => 'Billete';

  @override
  String get legFamilyFree => 'Libre';

  @override
  String get legFamilyStop => 'Parada';

  @override
  String get journeyHome => 'Casa';

  @override
  String get journeyHomeMine => 'Tu casa';

  @override
  String journeyHomeOf(String name) {
    return 'Casa de $name';
  }

  @override
  String get journeyUntitled => 'Desplazamiento';

  @override
  String get journeyYou => 'Tú';

  @override
  String journeyFromHome(String name, String time) {
    return '$name sale de casa a las $time';
  }

  @override
  String journeyYouFromHome(String time) {
    return 'Sales de casa a las $time';
  }

  @override
  String journeyLeaveAt(String time) {
    return 'Salir a las $time';
  }

  @override
  String journeyMeeting(String time) {
    return 'Encuentro a las $time';
  }

  @override
  String get journeyMeetingHere => 'Punto de encuentro';

  @override
  String get journeyMeetingTitle => 'Encuentro';

  @override
  String get journeyMeetingHint =>
      'Antes del encuentro cada uno tiene sus tramos; el encuentro es el primer tramo común.';

  @override
  String get journeyMeetingTime => 'Hora del encuentro';

  @override
  String journeyMeetingAuto(String time) {
    return 'Vacío = calculada ($time)';
  }

  @override
  String get journeyMeetingNote => 'Indicaciones para el encuentro';

  @override
  String journeyStepsShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mostrar los $count pasos',
      one: 'Mostrar el paso',
    );
    return '$_temp0';
  }

  @override
  String get journeyStepsHide => 'Ocultar los pasos';

  @override
  String get journeyBlockMenu => 'Acciones del desplazamiento';

  @override
  String get journeyEdit => 'Editar el desplazamiento';

  @override
  String get journeyDefaultPosition => 'Volver a la posición predeterminada';

  @override
  String journeyLegCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tramos',
      one: '1 tramo',
      zero: 'Ningún tramo',
    );
    return '$_temp0';
  }

  @override
  String get journeyHasWarnings => 'Horarios por revisar';

  @override
  String get journeyTitleField => 'Título (opcional)';

  @override
  String get journeyDateField => 'Día';

  @override
  String get journeyDateHint =>
      'Hace falta sin billetes ni hora de salida fija: se sale cuando terminan las paradas anteriores.';

  @override
  String get journeyLegsTitle => 'Tramos';

  @override
  String get journeyLegsNone =>
      'Añade el primer tramo: un vuelo, un tren, un taxi, el coche hasta el aparcamiento…';

  @override
  String get journeyAddFirstLeg => 'Añadir el primer tramo';

  @override
  String get journeyAddLeg => 'Añadir tramo';

  @override
  String get journeyAddBefore => 'Añadir antes';

  @override
  String get journeyAddAfter => 'Añadir después';

  @override
  String get journeyLegMenu => 'Acciones del tramo';

  @override
  String get journeyLegNew => 'Nuevo tramo';

  @override
  String get journeyLegEdit => 'Editar tramo';

  @override
  String get journeyLegDelete => 'Eliminar tramo';

  @override
  String get journeyDelete => 'Eliminar desplazamiento';

  @override
  String journeyDeleteConfirm(String name) {
    return '¿Eliminar «$name» con todos sus tramos? Los documentos vinculados se quedan, sin el vínculo.';
  }

  @override
  String get journeyDefaults => 'Márgenes';

  @override
  String get journeyDefaultsTitle => 'Márgenes de los desplazamientos';

  @override
  String get journeyDefaultsIntro =>
      'Valen para todos los tramos del viaje que no tienen los suyos. Un vuelo de más de 3500 km es intercontinental.';

  @override
  String get journeyDefaultsReset => 'Valores predeterminados';

  @override
  String get defaultsFlightAdvance => 'En el aeropuerto antes de un vuelo';

  @override
  String get defaultsLongHaulAdvance => 'Antes de un vuelo intercontinental';

  @override
  String get defaultsTrainAdvance =>
      'En la estación antes de un tren o autobús';

  @override
  String get defaultsFerryAdvance => 'En el puerto antes de un ferry';

  @override
  String get defaultsFlightExit => 'Para salir del aeropuerto';

  @override
  String get defaultsBaggageExit => 'De más con equipaje facturado';

  @override
  String get defaultsFerryExit => 'Para desembarcar del ferry';

  @override
  String get defaultsShuttle => 'Lanzadera del aparcamiento';

  @override
  String get defaultsFlightConnection => 'Conexión mínima entre vuelos';

  @override
  String get defaultsTrainConnection => 'Conexión mínima entre trenes';

  @override
  String get minutesShort => 'min';

  @override
  String get legStopPlace => 'Dónde';

  @override
  String get legPlaceRequired => 'Elige el lugar de la parada.';

  @override
  String get legTimesRequired =>
      'Indica la hora de salida y de llegada del billete.';

  @override
  String get legTerminal => 'Terminal';

  @override
  String legTerminalValue(String terminal) {
    return 'Terminal $terminal';
  }

  @override
  String get legCheckedBaggage => 'Equipaje facturado';

  @override
  String get legMargins => 'Márgenes de este tramo';

  @override
  String legMarginsHint(int advance, int exit) {
    return 'Vacío = los del viaje: $advance min antes, $exit min para salir';
  }

  @override
  String get legMarginsHintNew => 'Vacío = los del viaje';

  @override
  String get legAdvance => 'Antelación';

  @override
  String get legExit => 'Para salir';

  @override
  String get legMinConnection => 'Conexión mínima';

  @override
  String get legDelay => 'Retraso';

  @override
  String get legDelayHint => 'Anunciado: mueve salida y llegada';

  @override
  String get legDurationManual => 'Duración';

  @override
  String get legDurationManualHint => 'Vacío = calculada por el recorrido';

  @override
  String get legDurationStop => 'Duración';

  @override
  String get legDurationStopHint => 'Vacío = la duración típica de la parada';

  @override
  String get legFixedDeparture => 'Salida a una hora fija';

  @override
  String get legFixedDepartureHint =>
      'Sin ella, se sale lo más tarde posible antes de un billete o lo antes posible después.';

  @override
  String get legDriver => 'Quién conduce';

  @override
  String get legDriverNone => 'Sin indicar';

  @override
  String legDriverValue(String name) {
    return 'conduce $name';
  }

  @override
  String get legDriverYou => 'conduces tú';

  @override
  String get legShuttle => 'Con lanzadera';

  @override
  String get legShuttleMinutes => 'Lanzadera';

  @override
  String legShuttleMinutesHint(int minutes) {
    return 'Vacío = $minutes min (márgenes del viaje)';
  }

  @override
  String get legOperator => 'Operador';

  @override
  String get legPassengersHint =>
      'Nadie seleccionado = todos. Antes del encuentro cada uno puede tener sus tramos.';

  @override
  String get legTooFarWalk =>
      'Demasiado lejos a pie: cambia de medio o añade un desplazamiento';

  @override
  String get legTooFarBike =>
      'Demasiado lejos en bici: cambia de medio o añade un desplazamiento';

  @override
  String dayTooFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tramos demasiado largos para el medio',
      one: '1 tramo demasiado largo para el medio',
    );
    return '$_temp0';
  }

  @override
  String get legEstimated => 'duración estimada';

  @override
  String legLate(String duration) {
    return 'Se llega $duration después de la hora aconsejada';
  }

  @override
  String legShortConnection(String duration) {
    return 'Conexión de solo $duration';
  }

  @override
  String get homeLabel => 'Casa';

  @override
  String get homeNone => 'Sin configurar';

  @override
  String get homeSet => 'Configurar';

  @override
  String get homeChange => 'Cambiar';

  @override
  String get homeClear => 'Quitar';

  @override
  String get homeHint =>
      'Desde dónde sales para el primer desplazamiento de un viaje. Solo tú ves dónde: los demás ven «sale de casa».';

  @override
  String get homePick => '¿Dónde vives?';

  @override
  String get homePickHint => 'Dirección o lugar cercano: solo lo ves tú.';

  @override
  String reminderJourneyTitle(int minutes, String name) {
    return 'Se sale en $minutes min: $name';
  }

  @override
  String reminderJourneyBody(String time, String place, String leg) {
    return 'Salir a las $time desde $place ($leg)';
  }

  @override
  String reminderJourneyBodyShort(String time) {
    return 'Salir a las $time';
  }

  @override
  String offlineEditJourney(String name) {
    return 'Desplazamiento «$name» modificado';
  }

  @override
  String get notifJourneyOnTimeAny => 'De nuevo en hora';

  @override
  String notifJourneyOnTime(String leg) {
    return '$leg de nuevo en hora';
  }

  @override
  String notifJourneyLateAny(String duration) {
    return 'Retraso de $duration';
  }

  @override
  String notifJourneyLate(String leg, String duration) {
    return '$leg con retraso de $duration';
  }

  @override
  String notifJourneyEarlyAny(String duration) {
    return 'Adelanto de $duration';
  }

  @override
  String notifJourneyEarly(String leg, String duration) {
    return '$leg con adelanto de $duration';
  }

  @override
  String notifJourneyArrival(String what, String time) {
    return '$what: llegada a las $time';
  }

  @override
  String notifJourneyArrivalAt(String what, String place, String time) {
    return '$what: llegada a $place a las $time';
  }

  @override
  String parkedLevel(String level) {
    return 'Planta $level';
  }

  @override
  String parkedSpot(String spot) {
    return 'Plaza $spot';
  }

  @override
  String parkedTicket(String ticket) {
    return 'Tique $ticket';
  }

  @override
  String parkedCarAt(String place) {
    return 'Coche dejado en $place';
  }

  @override
  String rentalPickedUpAt(String place) {
    return 'Coche recogido en $place';
  }

  @override
  String parkedCarValue(String where) {
    return 'Coche: $where';
  }

  @override
  String get parkedCarUnknown => 'No se ha anotado dónde se dejó el coche.';

  @override
  String get parkedCarAddPhoto => 'Foto del coche';

  @override
  String get parkedCarPhotoQueued =>
      'Foto añadida: se sube en cuanto haya conexión.';

  @override
  String get parkedCarTitle => 'Dónde dejé el coche';

  @override
  String get parkedCarHint =>
      'Anótalo al dejarlo: a la vuelta lo encontrarás en la parada para recogerlo.';

  @override
  String get parkedLevelField => 'Planta';

  @override
  String get parkedSpotField => 'Fila o plaza';

  @override
  String get parkedTicketField => 'Número del tique';

  @override
  String get parkedNoteField => 'Indicaciones';

  @override
  String get parkedNoteHint => 'P. ej. junto al ascensor azul';

  @override
  String get parkedCarPhotoLater =>
      'Guardada la parada, podrás añadir fotos del coche.';

  @override
  String get legRate => 'Tarifa';

  @override
  String get legRateHint => 'Como texto, p. ej. 12 € al día';

  @override
  String legRateValue(String rate) {
    return 'Tarifa $rate';
  }

  @override
  String get legOpeningHours => 'Horario';

  @override
  String get legOpeningHoursHint => 'P. ej. 6–24, llaves en la caja';

  @override
  String legOpeningHoursValue(String hours) {
    return 'Horario: $hours';
  }

  @override
  String get legPairedParking => 'Dónde lo dejaste';

  @override
  String get legPairedRental => 'Dónde lo recogiste';

  @override
  String get legPairedNone => 'Ninguna';

  @override
  String get legPairedNoneParking =>
      'El viaje aún no tiene una parada donde se deja el coche.';

  @override
  String get legPairedNoneRental =>
      'El viaje aún no tiene la recogida de un coche de alquiler.';

  @override
  String get legNeedsTimes => 'Horarios por completar';

  @override
  String get legNeedsTimesHint =>
      'Billete por completar: indica día y hora de salida y de llegada.';

  @override
  String legDelayed(String duration) {
    return 'Con retraso de $duration';
  }

  @override
  String legEarly(String duration) {
    return 'Con adelanto de $duration';
  }

  @override
  String legDelayTitle(String leg) {
    return 'Retraso: $leg';
  }

  @override
  String get legDelayIntro =>
      'El resto del desplazamiento se mueve y quien hace el trayecto recibe un aviso con la hora de llegada.';

  @override
  String get legDelayOnTime => 'En hora';

  @override
  String get legDelayAction => 'Indicar un retraso';

  @override
  String get legDelaySaved =>
      'Retraso indicado: quien hace el trayecto recibe un aviso.';

  @override
  String get legAddExpense => 'Añadir como gasto';

  @override
  String legExpenseValue(String amount) {
    return 'Gasto anotado: $amount';
  }

  @override
  String expenseFromLeg(String leg) {
    return 'Del trayecto: $leg';
  }

  @override
  String get journeyReverse => 'Crear la vuelta';

  @override
  String get journeyReverseIntro =>
      'Los trayectos se invierten: los billetes quedan por completar con horarios, número y reserva.';

  @override
  String get journeyReverseIntroTicket =>
      'Los trayectos se invierten. Del billete ya puedes escribir horarios y número; la reserva y los asientos se completan después.';

  @override
  String get journeyReverseCreatedTimed =>
      'Vuelta creada con los horarios del billete.';

  @override
  String get journeyReverseCreate => 'Crear';

  @override
  String get journeyReverseCreated =>
      'Vuelta creada: completa los billetes con horarios y número.';

  @override
  String get journeyQuickStart => '¿Cómo vas?';

  @override
  String get journeyQuickStartHint =>
      'Una plantilla o tres preguntas preparan los trayectos; luego completas horarios y detalles.';

  @override
  String get journeyWizardOpen => 'Responde a tres preguntas';

  @override
  String get journeyLegsOneByOne => 'O añade los trayectos uno a uno.';

  @override
  String get templateCarParkingFlight => 'Coche + aparcamiento + vuelo';

  @override
  String get templateTrainFlight => 'Tren + vuelo';

  @override
  String get templateFlightShuttle => 'Vuelo + lanzadera';

  @override
  String get wizardTitle => 'Nuevo desplazamiento';

  @override
  String wizardStep(int step, int total) {
    return 'Pregunta $step de $total';
  }

  @override
  String get wizardBack => 'Atrás';

  @override
  String get wizardNext => 'Siguiente';

  @override
  String get wizardCreate => 'Crear el desplazamiento';

  @override
  String get wizardMainQuestion => '¿Con qué viajas?';

  @override
  String get wizardTicketTimes => 'Horarios del billete, si ya los conoces';

  @override
  String get wizardTimesLater =>
      'Horas locales, como en el billete. Si aún no las conoces, déjalas vacías: se completan después en el trayecto, con la reserva y los asientos.';

  @override
  String wizardApproachQuestion(String place) {
    return '¿Cómo llegas a $place?';
  }

  @override
  String wizardOnwardQuestion(String place) {
    return 'Desde $place, ¿cómo sigues?';
  }

  @override
  String get wizardOrigin => 'Desde dónde sales';

  @override
  String get wizardDestination => 'Adónde vas';

  @override
  String get wizardAirportFrom => 'Aeropuerto de salida';

  @override
  String get wizardAirportTo => 'Aeropuerto de llegada';

  @override
  String get wizardStationFrom => 'Estación de salida';

  @override
  String get wizardStationTo => 'Estación de llegada';

  @override
  String get wizardPortFrom => 'Puerto de salida';

  @override
  String get wizardPortTo => 'Puerto de llegada';

  @override
  String get wizardCarParking => 'Coche y aparcamiento';

  @override
  String get wizardAlreadyThere => 'Ya estoy allí';

  @override
  String get wizardShuttle => 'Lanzadera';

  @override
  String get wizardRental => 'Coche de alquiler';

  @override
  String get wizardPickedUp => 'Me vienen a buscar';

  @override
  String get wizardNothingAfter => 'Nada';

  @override
  String get wizardParkingHint =>
      'El aparcamiento se pone en la salida, con lanzadera: lugar, tarifa y plaza se cambian en la parada.';

  @override
  String get wizardOriginRequired => 'Indica desde dónde sales.';

  @override
  String get wizardDestinationRequired => 'Indica adónde vas.';

  @override
  String offlineStepDone(String step) {
    return 'Paso hecho: $step';
  }

  @override
  String offlineStepUndone(String step) {
    return 'Paso por hacer: $step';
  }

  @override
  String get docKindIdCard => 'Documento de identidad';

  @override
  String get docKindPassport => 'Pasaporte';

  @override
  String get docKindVisa => 'Visado';

  @override
  String get docKindTravelAuthorization =>
      'Autorización de viaje (ESTA, eTA...)';

  @override
  String get docKindDrivingLicence => 'Permiso de conducir';

  @override
  String docNeedsPassport(String place) {
    return 'Para $place hace falta el pasaporte, válido hasta el final del viaje.';
  }

  @override
  String docExpired(String kind, String country, String date) {
    return '$kind ($country) caducó el $date.';
  }

  @override
  String docExpiresDuring(String kind, String country, String date) {
    return '$kind ($country) caduca el $date, antes del final del viaje.';
  }

  @override
  String get docsLabel => 'Documentos';

  @override
  String get docsNone => 'Ningún documento';

  @override
  String docExpiresOn(String date) {
    return 'caduca el $date';
  }

  @override
  String get docsHint =>
      'Tipo, país y caducidad de tus documentos: solo los ves tú, para los avisos de los viajes.';

  @override
  String get docsAdd => 'Añadir documento';

  @override
  String get docsEdit => 'Editar documento';

  @override
  String get docsKind => 'Tipo';

  @override
  String get docsCountry => 'País';

  @override
  String get docsExpires => 'Caducidad';

  @override
  String get docsNoNumbers =>
      'El número del documento no hace falta y no se guarda.';

  @override
  String get legBaggageAllowance => 'Franquicia de equipaje';

  @override
  String get legBaggageAllowanceHint =>
      'P. ej. 1 equipaje de mano 10 kg + 1 facturado 23 kg';

  @override
  String get legCheckInHours => 'Check-in online desde';

  @override
  String get legCheckInHoursHint => 'Horas antes de la salida';

  @override
  String get hoursShort => 'h';

  @override
  String get legCheckInUrl => 'Enlace del check-in';

  @override
  String get todayJourneyDone => 'Todos los pasos hechos';

  @override
  String todayStepsDone(int done, int total) {
    return '$done de $total pasos hechos';
  }

  @override
  String meetingOnTheWay(String name) {
    return '$name: en camino';
  }

  @override
  String meetingArrived(String name, String time) {
    return '$name: en el punto de encuentro desde las $time';
  }

  @override
  String get todayStepNavigate => 'Navegar';

  @override
  String get todayCheckIn => 'Check-in online';

  @override
  String get todayCheckInFailed => 'No consigo abrir el check-in.';

  @override
  String zoneShift(String shift) {
    return 'Zona horaria: $shift';
  }

  @override
  String get jetLagEast => 'jet lag: acostarse antes y luz por la mañana';

  @override
  String get jetLagWest =>
      'jet lag: luz por la tarde, despierto hasta la noche';

  @override
  String reminderShuttleTitle(int minutes) {
    return 'Lanzadera en $minutes min';
  }

  @override
  String reminderShuttleBody(String time, String place) {
    return 'La lanzadera a la terminal sale a las $time desde $place';
  }

  @override
  String reminderBoardingTitle(String leg) {
    return 'Embarque en breve: $leg';
  }

  @override
  String reminderBoardingBody(String boarding, String departure) {
    return 'Embarque hacia las $boarding, salida a las $departure';
  }

  @override
  String reminderCheckInTitle(String leg) {
    return 'Check-in online abierto: $leg';
  }

  @override
  String reminderCheckInBody(String date, String time) {
    return 'Salida el $date a las $time';
  }

  @override
  String get packingAllowances => 'Franquicia de equipaje';

  @override
  String get packingLiquidsWord => 'líquidos';

  @override
  String get packingLiquids =>
      'Líquidos en bolsa transparente (máx. 100 ml cada uno)';

  @override
  String get packingLiquidsAdd => 'Con un vuelo: añade los líquidos en bolsa';

  @override
  String get serverTitle => 'Tu servidor';

  @override
  String get serverHint =>
      'Travel Planner funciona con el servidor de tu grupo. Escribe su dirección: te la da quien lo gestiona.';

  @override
  String get serverLabel => 'Dirección del servidor';

  @override
  String get serverContinue => 'Continuar';

  @override
  String get serverChange => 'Cambiar';

  @override
  String get serverChangeTitle => 'Cambiar de servidor';

  @override
  String get serverChangeHint =>
      'Saldrás de tu cuenta y la app se reiniciará. Los viajes y mapas guardados en el teléfono se borran; los del servidor se conservan.';

  @override
  String serverCurrent(String server) {
    return 'Servidor: $server';
  }

  @override
  String get accountServer => 'Servidor';

  @override
  String get serverErrorInvalid =>
      'Esto no parece una dirección. Escríbela como viajes.example.com.';

  @override
  String get serverErrorInsecure =>
      'Hace falta una dirección https://: con http:// el acceso y los viajes pasarían sin cifrar por Internet.';

  @override
  String get serverErrorUnreachable =>
      'El servidor no responde. Comprueba la dirección y la conexión.';

  @override
  String get serverErrorCertificate =>
      'El certificado de este servidor no es válido. Avisa a quien lo gestiona.';

  @override
  String get serverErrorOther =>
      'En esta dirección no hay un servidor de Travel Planner.';

  @override
  String get serverErrorSave =>
      'No se ha podido guardar la dirección. Vuelve a intentarlo.';

  @override
  String get serverPendingTitle =>
      '¿Cambiar de servidor sin enviar los cambios?';

  @override
  String serverPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Hay $count cambios hechos sin conexión que aún no se han enviado: si cambias de servidor, se perderán. Vuelve a conectarte para enviarlos.',
      one: 'Hay un cambio hecho sin conexión que aún no se ha enviado: si cambias de servidor, se perderá. Vuelve a conectarte para enviarlo.',
    );
    return '$_temp0';
  }

  @override
  String get serverChangeAnyway => 'Cambiar de todos modos';

  @override
  String get serverOldUnreachableTitle => 'El servidor actual no responde';

  @override
  String serverOldUnreachable(String server) {
    return 'Puedes cambiar igualmente. El teléfono olvida enseguida tu acceso a $server; en el servidor la sesión sigue abierta hasta que caduque.';
  }

  @override
  String get serverRestart =>
      'Para terminar el cambio de servidor, cierra la app y vuelve a abrirla.';

  @override
  String get loginSessionExpired =>
      'La sesión ha caducado: vuelve a acceder para continuar.';

  @override
  String loginSessionExpiredWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count cambios aún sin enviar se conservan en este dispositivo: se enviarán',
      one: 'Un cambio aún sin enviar se conserva en este dispositivo: se enviará',
    );
    return 'La sesión ha caducado. $_temp0 cuando vuelvas a entrar con la misma cuenta.';
  }

  @override
  String get offlineServerOutdated =>
      'El servidor aún no conoce esta función: hay que actualizarlo. El cambio queda en espera.';

  @override
  String get offlineFileMissing => 'El archivo ya no está en el dispositivo.';

  @override
  String get offlineStuckShort => 'Envío en espera';

  @override
  String get offlineStuck =>
      'El servidor no ha podido guardar algún cambio: la app lo reintenta sola.';

  @override
  String get offlineQueueTitle => 'Por enviar';

  @override
  String get offlineQueueEmpty => 'Se ha enviado todo.';

  @override
  String get offlineDiscard => 'Descartar';

  @override
  String get offlineDiscardTitle => '¿Descartar este cambio?';

  @override
  String offlineDiscardMessage(String name) {
    return '«$name» no se enviará y se perderá. Los demás siguen en la cola.';
  }

  @override
  String tripShortenNights(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alojamientos',
      one: '1 alojamiento',
    );
    return 'las últimas noches de $_temp0';
  }

  @override
  String legHomeLocked(String name) {
    return 'Pasa por la casa de $name: la salida, la llegada y el medio solo los cambia $name.';
  }

  @override
  String get passTitle => 'Tarjeta de embarque';

  @override
  String get passImport => 'Desde una tarjeta de embarque';

  @override
  String get passUnreadable =>
      'El archivo no se puede leer: hace falta la tarjeta de embarque en formato .pkpass, la que se añade al Wallet.';

  @override
  String get passNotBoarding =>
      'Este archivo es otro tipo de entrada: aquí solo se leen tarjetas de embarque.';

  @override
  String get passDestination => 'Dónde guardarla';

  @override
  String get passNewJourney => 'Nuevo desplazamiento';

  @override
  String passComplete(String ticket) {
    return 'Completar $ticket';
  }

  @override
  String passAddTo(String journey) {
    return 'Añadir a $journey';
  }

  @override
  String get passDepartureUncertain =>
      'La hora de salida podría ser la de embarque: compruébala en el billete.';

  @override
  String get passArrivalMissing =>
      'La tarjeta de embarque no dice cuándo se llega: escríbelo tú. Sin eso, el billete queda por completar y la salida va en las notas.';

  @override
  String get passArrivalKept =>
      'La tarjeta de embarque no dice cuándo se llega: escríbelo tú; si no, el billete conserva los horarios que ya tiene.';

  @override
  String get passTimesMissing =>
      'Los horarios no están en la tarjeta de embarque: escríbelos tú, o déjalos vacíos y completa el billete después. Son horas locales.';

  @override
  String passOutsideTrip(String date) {
    return 'El $date está fuera de las fechas del viaje.';
  }

  @override
  String get passReplace => 'Sustituir los datos ya escritos';

  @override
  String passReplaceHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datos son distintos de los del billete del viaje.',
      one: 'Un dato es distinto del billete del viaje.',
    );
    return '$_temp0';
  }

  @override
  String get passAttach => 'Añadir el archivo a los documentos';

  @override
  String get passAttachHint =>
      'Lo ve todo el grupo, con el nombre del pasajero y el código de barras.';

  @override
  String passDepartureNote(String date, String time) {
    return 'Salida leída de la tarjeta de embarque: $date, $time';
  }

  @override
  String get passDepartureRequired =>
      'Escribe también la hora de salida, o quita la de llegada.';

  @override
  String get passSaved => 'Billete guardado.';

  @override
  String get passSavedAttached =>
      'Billete guardado. El archivo llega a los documentos en cuanto haya conexión.';

  @override
  String get incomingTripTitle => '¿En qué viaje?';

  @override
  String get incomingNoTrips =>
      'No hay viajes que puedas modificar: crea uno y vuelve a compartir.';

  @override
  String get incomingUnsupported =>
      'Desde otra app se añaden PDF, imágenes, textos, tarjetas de embarque y enlaces de lugares.';

  @override
  String get incomingUnreadable =>
      'El archivo compartido no se puede leer: vuelve a intentarlo desde la otra app.';

  @override
  String get incomingContinue => 'Continuar';

  @override
  String get incomingPlaceTitle => 'Guardar un lugar';

  @override
  String get incomingPlaceLooking => 'Buscando el lugar del enlace…';

  @override
  String get incomingPlacePoint => 'El punto del enlace';

  @override
  String get incomingPlaceName => 'Nombre del lugar';

  @override
  String get incomingPlaceNameRequired => 'Ponle un nombre al lugar.';

  @override
  String get incomingPlacePick => 'Elige el lugar que guardar.';

  @override
  String get incomingPlaceResults => 'O uno de estos, con dirección y horario';

  @override
  String get incomingPlaceTrip => 'Añadir también a un viaje';

  @override
  String get incomingPlaceNoTrip => 'Solo a mis lugares';

  @override
  String get incomingPlaceDay => 'Día';

  @override
  String incomingPlaceSaved(String name) {
    return '“$name” está en tus lugares.';
  }

  @override
  String incomingPlaceAdded(String name) {
    return '“$name” está en el viaje y en tus lugares.';
  }
}
