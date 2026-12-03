import 'package:travel_planner/features/admin/system_status_repository.dart';

/// Controllo delle 14:05 su un server con Immich spento: un problema e due avvisi.
final sampleCheckedAt = DateTime(2026, 12, 1, 14, 5);

String _utc(DateTime local) => local.toUtc().toIso8601String();

SystemStatus sampleSystemStatus({DateTime? checkedAt}) {
  final at = checkedAt ?? sampleCheckedAt;
  StatusFact url(String value) => StatusFact('url', value, StatusFactKind.url);
  StatusFact count(String key, int value) => StatusFact(key, '$value', StatusFactKind.count);
  StatusFact bytes(String key, int value) => StatusFact(key, '$value', StatusFactKind.bytes);
  StatusFact time(String key, Duration ago) => StatusFact(key, _utc(at.subtract(ago)), StatusFactKind.dateTime);
  const mb = 1024 * 1024;
  return SystemStatus(
    checkedAt: at,
    overall: StatusLevel.error,
    items: [
      StatusItem(key: 'api', group: 'server', level: StatusLevel.ok, state: 'working', facts: [
        const StatusFact('version', '1.4.0'),
        const StatusFact('commit', '68a6866e1f2b'),
        const StatusFact('environment', 'Production'),
        time('startedAt', const Duration(days: 2, hours: 10)),
        const StatusFact('runtime', '.NET 10.0.15'),
        bytes('memory', 186 * mb),
      ]),
      StatusItem(key: 'database', group: 'server', level: StatusLevel.ok, state: 'working', latencyMs: 3, facts: [
        const StatusFact('postgres', '17.5'),
        const StatusFact('postgis', '3.5.2'),
        bytes('databaseSize', 48 * mb),
        const StatusFact('lastMigration', '20261201114606_TripFoldersAndPhotos'),
        count('pendingMigrations', 0),
      ]),
      StatusItem(key: 'storage', group: 'server', level: StatusLevel.ok, state: 'working', facts: [
        bytes('free', 33500 * mb),
        bytes('total', 78000 * mb),
        count('files', 214),
        bytes('filesSize', 412 * mb),
      ]),
      StatusItem(key: 'databaseBackup', group: 'server', level: StatusLevel.ok, state: 'working', facts: [
        time('lastBackup', const Duration(hours: 11, minutes: 35)),
        bytes('backupSize', 21 * mb),
        count('backups', 21),
        time('lastCheck', const Duration(days: 3, hours: 11)),
        bytes('free', 33500 * mb),
      ]),
      StatusItem(key: 'backup', group: 'server', level: StatusLevel.ok, state: 'working', facts: [
        time('lastBackup', const Duration(hours: 11, minutes: 5)),
        bytes('backupSize', 75 * mb),
        count('backups', 14),
        bytes('free', 33500 * mb),
      ]),
      StatusItem(key: 'authelia', group: 'access', level: StatusLevel.ok, state: 'working', latencyMs: 41, facts: [url('https://auth.example.com')]),
      StatusItem(key: 'lldap', group: 'access', level: StatusLevel.ok, state: 'working', latencyMs: 12, facts: [url('https://utenti.example.com')]),
      StatusItem(key: 'users', group: 'access', level: StatusLevel.ok, state: 'info', facts: [
        count('accounts', 6),
        count('blocked', 1),
        count('recentLogins', 5),
        count('notLinked', 0),
        count('sessions', 9),
      ]),
      StatusItem(key: 'accessBackup', group: 'access', level: StatusLevel.ok, state: 'working', facts: [
        time('lastBackup', const Duration(hours: 11, minutes: 10)),
        bytes('backupSize', 2 * mb),
        count('backups', 14),
        bytes('free', 33500 * mb),
      ]),
      StatusItem(key: 'valhalla', group: 'services', level: StatusLevel.ok, state: 'working', latencyMs: 18, facts: [url('http://valhalla:8002')]),
      StatusItem(key: 'otp', group: 'services', level: StatusLevel.off, state: 'disabled', facts: [url('http://otp:8080')]),
      StatusItem(key: 'photon', group: 'services', level: StatusLevel.ok, state: 'working', latencyMs: 22, facts: [url('http://photon:2322')]),
      StatusItem(key: 'photonFallback', group: 'services', level: StatusLevel.warning, state: 'slow', latencyMs: 2380,
          facts: [url('https://photon.komoot.io')]),
      const StatusItem(key: 'overpass', group: 'services', level: StatusLevel.off, state: 'notConfigured'),
      StatusItem(key: 'weather', group: 'services', level: StatusLevel.ok, state: 'working', latencyMs: 160, facts: [
        url('https://api.open-meteo.com'),
        const StatusFact('rainAlerts', 'true', StatusFactKind.bool),
      ]),
      StatusItem(key: 'exchangeRates', group: 'services', level: StatusLevel.ok, state: 'working', latencyMs: 173, facts: [
        url('https://www.ecb.europa.eu/stats/eurofxref'),
        const StatusFact('lastRates', '2026-11-30', StatusFactKind.date),
      ]),
      StatusItem(key: 'immich', group: 'services', level: StatusLevel.error, state: 'unreachable',
          error: 'Immich non raggiungibile: Connection refused (immich:2283)', facts: [url('https://foto.example.com')]),
      StatusItem(key: 'rainJob', group: 'jobs', level: StatusLevel.ok, state: 'working', facts: [
        const StatusFact('interval', '1800', StatusFactKind.duration),
        time('lastRun', const Duration(minutes: 5)),
        count('alertsSent', 0),
      ]),
      StatusItem(key: 'folderJob', group: 'jobs', level: StatusLevel.warning, state: 'jobFailed',
          error: 'Connection refused (immich:2283)', facts: [
        const StatusFact('interval', '1800', StatusFactKind.duration),
        time('lastRun', const Duration(minutes: 17)),
        count('tripsChecked', 9),
        count('failures', 2),
        count('queue', 0),
      ]),
      StatusItem(key: 'ratesJob', group: 'jobs', level: StatusLevel.ok, state: 'working', facts: [
        time('lastRun', const Duration(hours: 20)),
        count('ratesDays', 1),
      ]),
    ],
  );
}

class FakeSystemStatusRepository implements SystemStatusRepository {
  FakeSystemStatusRepository({SystemStatus? status, this.fail = false}) : status = status ?? sampleSystemStatus();

  SystemStatus status;
  bool fail;

  /// Quante volte si è chiesto di rifare i controlli ("Ricontrolla").
  int refreshes = 0;

  @override
  Future<SystemStatus> load({bool refresh = false}) async {
    if (refresh) refreshes++;
    if (fail) throw Exception('Server non raggiungibile');
    return status;
  }
}
