import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Su Android i dati salvati per l'uso offline stanno in un file nella cartella privata dell'app.
Future<Database> openOfflineDatabase() async {
  final dir = await getApplicationSupportDirectory();
  return databaseFactoryIo.openDatabase(p.join(dir.path, 'offline.db'));
}
