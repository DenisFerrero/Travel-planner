import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sembast/sembast_memory.dart';
import 'package:travel_planner/core/offline/offline_files_io.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/trips/application/offline_sync.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

void main() {
  late Directory temp;
  late DirectoryOfflineFiles files;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('offline_files_test');
    files = DirectoryOfflineFiles(() async => Directory(p.join(temp.path, 'offline_files')));
  });

  tearDown(() => temp.delete(recursive: true));

  /// Un "video" scelto su Android: la copia nella cache dell'app.
  Future<String> picked(int size) async {
    final file = File(p.join(temp.path, 'cache', 'picked-1.mp4'));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List.filled(size, 7));
    return file.path;
  }

  test('un file scelto entra nella coda spostandolo, senza leggerlo', () async {
    final source = await picked(1000);

    await files.adopt('upload-1', source);

    expect(File(source).existsSync(), isFalse);
    final queued = await files.path('upload-1');
    expect(File(queued!).lengthSync(), 1000);
    expect(await files.path('upload-2'), isNull);
    await files.delete('upload-1');
    expect(await files.path('upload-1'), isNull);
  });

  test('un video in coda parte dal suo file e poi esce dalla coda', () async {
    final store = OfflineStore(() => newDatabaseFactoryMemory().openDatabase('offline.db'), files: files);
    final trips = FakeTripsRepository(withHotel: true);
    final container = ProviderContainer(overrides: [
      offlineStoreProvider.overrideWithValue(store),
      tripsRepositoryProvider.overrideWithValue(trips),
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
    ]);
    addTearDown(container.dispose);

    final id = await store.enqueueUpload(tripId: 't-roma', fileName: 'VID_1.mp4', path: await picked(2048), kind: PendingUpload.photo);
    final upload = (await store.pendingUploads()).single;
    expect(upload.id, id);
    expect(await store.uploadPath(upload), isNotNull);

    await container.read(offlineSyncProvider.notifier).flush();

    expect(trips.photoUploads, [('t-roma', 'VID_1.mp4', 2048)]);
    expect(await store.pendingUploads(), isEmpty);
    expect(await files.path('upload-$id'), isNull);
  });
}
