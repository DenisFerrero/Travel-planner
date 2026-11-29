import 'package:sembast_web/sembast_web.dart';

/// Sul web i dati salvati per l'uso offline stanno in IndexedDB.
Future<Database> openOfflineDatabase() => databaseFactoryWeb.openDatabase('travel_planner_offline');
