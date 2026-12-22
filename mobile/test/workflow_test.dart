import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:assetcare/features/assets/models/asset.dart';
import 'package:assetcare/features/assets/services/cached_assets_api.dart';
import 'package:assetcare/features/inspections/workflow_repository.dart';

import 'helpers/fake_day2_apis.dart' as helpers;

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:assetcare/core/database/local_record.dart';
import 'package:assetcare/core/database/local_store_io.dart';
import 'package:assetcare/core/storage/evidence_files.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/features/inspections/inspection_validation.dart';
import 'package:assetcare/features/inspections/inspections_api.dart';
import 'package:assetcare/features/synchronization/sync_provider.dart';

const owner = '12345678-1234-4234-8234-123456789012';
const other = '12345678-1234-4234-8234-123456789013';
LocalInspection record({SyncState state = SyncState.queued}) {
  final id = newSubmissionId();
  return LocalInspection(
    id: id,
    ownerId: owner,
    state: state,
    photos: ['photo.jpg'],
    payload: {
      'clientSubmissionId': id,
      'assetId': newSubmissionId(),
      'condition': 'GOOD',
      'remarks': '',
      'maintenanceRequired': false,
      'latitude': 0.0,
      'longitude': 0.0,
      'locationAccuracy': 5.0,
      'locationCapturedAt': DateTime.now().toUtc().toIso8601String(),
      'inspectedAt': DateTime.now().toUtc().toIso8601String(),
    },
  );
}

class OfflineAssets extends helpers.FakeAssetsApi {
  @override
  Future<Asset> detail(String id) async {
    if (this.fail) throw const ApiFailure('Offline fixture');
    return super.detail(id);
  }

  @override
  Future<Asset> byCode(String code) async {
    if (this.fail) throw const ApiFailure('Offline fixture');
    return super.byCode(code);
  }
}

class DetailGateway extends ApiGateway {
  DetailGateway() : super(Dio());
  ApiFailure? failure;
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    if (failure != null) throw failure!;
    return {
      'inspection': {
        'id': 'cached-inspection',
        'technicianId': owner,
        'status': 'PENDING',
      },
    };
  }
}

class Files extends EvidenceFiles {
  Files() : super(owner);
  bool missing = false;
  @override
  Future<Uint8List> read(String id, String name) async {
    if (missing) throw StateError('Missing fixture');
    return Uint8List.fromList([255, 216, 255, 0, 1, 2, 3, 4]);
  }

  @override
  Future<void> remove(String id, List<String> names) async {}
}

class Transport implements InspectionTransport {
  int submissions = 0, checks = 0, auths = 0;
  Map<String, dynamic>? committed;
  ApiFailure? authError, submitError;
  bool loseResponse = false;
  Completer<void>? gate;
  @override
  Future<void> authorize() async {
    auths++;
    if (authError != null) throw authError!;
    if (gate != null) await gate!.future;
  }

  @override
  Future<Map<String, dynamic>?> reconcile(String id) async {
    checks++;
    return committed?['clientSubmissionId'] == id ? committed : null;
  }

  @override
  Future<Map<String, dynamic>> submit(
    LocalInspection r,
    List<Uint8List> photos,
  ) async {
    submissions++;
    if (submitError != null) throw submitError!;
    committed = {
      ...r.payload,
      'id': newSubmissionId(),
      'clientSubmissionId': r.id,
      'technicianId': r.ownerId,
    };
    if (loseResponse) throw const ApiFailure('Lost response');
    return committed!;
  }
}

class GatedTransport extends Transport {
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<Map<String, dynamic>> submit(
    LocalInspection r,
    List<Uint8List> photos,
  ) async {
    if (!started.isCompleted) started.complete();
    await release.future;
    return super.submit(r, photos);
  }
}

SyncProvider sync(
  MemoryInspectionStore store,
  Transport api, {
  Files? files,
  bool Function()? authorized,
}) => SyncProvider(
  store: store,
  transport: api,
  files: files ?? Files(),
  authorized: authorized ?? () => true,
  listenConnectivity: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('stable UUIDs and inspection validation keep local sync distinct from review status', () {
    final row = record();
    expect(RegExp(r'^[a-f0-9-]{36}$').hasMatch(row.id), true);
    expect(validateInspection(row.payload, 1), isEmpty);
    expect(
      validateInspection({
        ...row.payload,
        'latitude': 91,
        'condition': 'BAD',
        'maintenanceRequired': true,
      }, 0).length,
      greaterThanOrEqualTo(4),
    );
    expect(LocalInspection.fromJson(row.toJson()).id, row.id);
    expect(row.state, SyncState.queued);
  });
  test('real SQLite persists drafts, queue, references and cached assets across reopening with owner isolation', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('assetcare-sqlite-');
    final path = '${dir.path}/fixture.db';
    Database? db;
    try {
      db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: SqliteInspectionStore.createSchema,
        ),
      );
      final a = SqliteInspectionStore(owner, database: () async => db!);
      final b = SqliteInspectionStore(other, database: () async => db!);
      final draft = record(state: SyncState.draft), queued = record();
      await a.put(draft);
      await a.put(queued);
      await a.cache('assets', 'fixture', {
        'id': 'fixture',
        'name': 'Cached fixture',
      });
      expect(await b.records(), isEmpty);
      expect(await b.cached('assets'), isEmpty);
      await expectLater(b.put(draft), throwsStateError);
      await b.remove(draft.id);
      expect((await a.records()).length, 2);
      await db.close();
      db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 1),
      );
      final restored = await a.records();
      expect(restored.map((r) => r.id), containsAll([draft.id, queued.id]));
      expect(restored.first.photos, ['photo.jpg']);
      expect((await a.cached('assets')).single['name'], 'Cached fixture');
    } finally {
      await db?.close();
      await dir.delete(recursive: true);
    }
  });
  test('private evidence uses safe owner paths, atomic files and refuses foreign paths and symlinks', () async {
    final dir = await Directory.systemTemp.createTemp('assetcare-evidence-');
    final files = EvidenceFiles(owner, directory: () async => dir);
    final id = newSubmissionId(),
        bytes = Uint8List.fromList([255, 216, 255, 0, 1, 2, 3, 4]);
    try {
      final name = await files.save(id, bytes);
      expect(await files.read(id, name), bytes);
      await expectLater(
        files.read(id, '../$name'),
        throwsA(isA<FileSystemException>()),
      );
      final foreign = EvidenceFiles(other, directory: () async => dir);
      await expectLater(
        foreign.read(id, name),
        throwsA(isA<FileSystemException>()),
      );
      final actual = File('${dir.path}/inspections/$owner/$id/$name');
      await actual.delete();
      final outside = File('${dir.path}/outside.jpg');
      await outside.writeAsBytes(bytes);
      await Link(actual.path).create(outside.path);
      await expectLater(
        files.remove(id, [name]),
        throwsA(isA<FileSystemException>()),
      );
      expect(await outside.exists(), true);
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test('one foreground worker handles duplicate triggers and confirms server identity', () async {
    final store = MemoryInspectionStore(owner),
        api = Transport()..gate = Completer();
    await store.put(record());
    final worker = sync(store, api);
    final first = worker.sync(), second = worker.sync();
    api.gate!.complete();
    await Future.wait([first, second]);
    expect(api.submissions, 1);
    expect(api.auths, 1);
    expect((await store.records()).single.state, SyncState.synced);
    expect(worker.lastSuccess, isNotNull);
    worker.dispose();
  });
  test('lost response reconciles committed inspection without uploading duplicate photos', () async {
    final store = MemoryInspectionStore(owner),
        api = Transport()..loseResponse = true;
    await store.put(record());
    final worker = sync(store, api);
    await worker.sync();
    final uncertain = (await store.records()).single;
    expect(uncertain.uncertain, true);
    expect(uncertain.state, SyncState.retryableFailure);
    await expectLater(worker.discard(uncertain), throwsStateError);
    await worker.retry(uncertain);
    expect(api.submissions, 1);
    expect((await store.records()).single.state, SyncState.synced);
    worker.dispose();
  });
  test(
    'startup restores interrupted SYNCING and reconciles before retry',
    () async {
      final store = MemoryInspectionStore(owner), api = Transport();
      final row = record(state: SyncState.syncing);
      await store.put(row);
      api.committed = {
        ...row.payload,
        'id': newSubmissionId(),
        'clientSubmissionId': row.id,
        'technicianId': owner,
      };
      final worker = sync(store, api);
      await worker.initialize();
      expect(api.submissions, 0);
      expect((await store.records()).single.state, SyncState.synced);
      worker.dispose();
    },
  );
  test(
    'network and server failures retain work and apply bounded backoff',
    () async {
      for (final status in [null, 503]) {
        final store = MemoryInspectionStore(owner),
            api = Transport()
              ..submitError = ApiFailure('Fixture unavailable', status: status);
        await store.put(record());
        final worker = sync(store, api);
        await worker.sync();
        final row = (await store.records()).single;
        expect(row.state, SyncState.retryableFailure);
        expect(row.photos, isNotEmpty);
        expect(
          row.nextAttempt!.difference(DateTime.now()).inSeconds,
          inInclusiveRange(8, 20),
        );
        await worker.sync();
        expect(api.submissions, 1);
        worker.dispose();
      }
    },
  );
  test('authentication failure stops queue and preserves pending data for the same owner', () async {
    final store = MemoryInspectionStore(owner),
        api = Transport()
          ..submitError = const ApiFailure('Expired', status: 401);
    await store.put(record());
    await store.put(record());
    final worker = sync(store, api);
    await worker.sync();
    expect(api.submissions, 1);
    expect((await store.records()).length, 2);
    worker.dispose();
    final denied = Transport()
      ..authError = const ApiFailure(
        'Device revoked',
        status: 401,
        code: 'DEVICE_REVOKED',
      );
    final next = sync(store, denied);
    await next.sync();
    expect(denied.submissions, 0);
    next.dispose();
  });
  test(
    'logout during authorization cannot submit or expose another owner data',
    () async {
      final store = MemoryInspectionStore(owner),
          api = Transport()..gate = Completer();
      await store.put(record());
      bool signedIn = true;
      final worker = sync(store, api, authorized: () => signedIn);
      final pending = worker.sync();
      signedIn = false;
      api.gate!.complete();
      await pending;
      expect(api.submissions, 0);
      expect((await store.records()).length, 1);
      worker.dispose();
    },
  );
  test('missing evidence is ACTION_REQUIRED and uncertain conflicts remain protected', () async {
    final store = MemoryInspectionStore(owner),
        api = Transport(),
        files = Files()..missing = true;
    await store.put(record());
    final worker = sync(store, api, files: files);
    await worker.sync();
    expect((await store.records()).single.state, SyncState.actionRequired);
    expect(api.submissions, 0);
    worker.dispose();
    final second = MemoryInspectionStore(owner),
        conflict = Transport()
          ..submitError = const ApiFailure('Conflict', status: 409);
    await second.put(record());
    final next = sync(second, conflict);
    await next.sync();
    final row = (await second.records()).single;
    expect(row.uncertain, true);
    await expectLater(next.discard(row), throwsStateError);
    next.dispose();
  });
  test(
    'incomplete drafts persist but cannot be queued; queued work is immutable',
    () async {
      final store = MemoryInspectionStore(owner),
          api = Transport(),
          worker = sync(store, api);
      final draft = record(state: SyncState.draft)..photos = [];
      await worker.save(draft, queue: false);
      await expectLater(worker.save(draft, queue: true), throwsStateError);
      expect((await store.records()).single.state, SyncState.draft);
      final complete = record(state: SyncState.draft);
      await worker.save(complete, queue: true, synchronize: false);
      await expectLater(worker.save(complete, queue: false), throwsStateError);
      worker.dispose();
    },
  );
  test('work queued after an active worker snapshot triggers a second serialized pass', () async {
    final store = MemoryInspectionStore(owner), api = GatedTransport();
    await store.put(record());
    final worker = sync(store, api), done = Completer<void>();
    worker.addListener(() {
      if (!done.isCompleted &&
          worker.records.length == 2 &&
          worker.records.every((r) => r.state == SyncState.synced)) {
        done.complete();
      }
    });
    final first = worker.sync();
    await api.started.future;
    await worker.save(record(state: SyncState.draft), queue: true);
    api.release.complete();
    await first;
    await done.future.timeout(const Duration(seconds: 2));
    expect(api.submissions, 2);
    worker.dispose();
  });
  test('offline assets are explicitly cached, owner-scoped and never fabricated for unknown QR codes', () async {
    final remote = OfflineAssets(), store = MemoryInspectionStore(owner);
    final api = CachedAssetsApi(remote, store);
    expect((await api.list()).assets.single.cachedAt, isNull);
    remote.fail = true;
    expect((await api.list()).assets.single.cachedAt, isNotNull);
    expect((await api.byCode(helpers.testAsset.assetCode)).cachedAt, isNotNull);
    await expectLater(api.byCode('UNKNOWN-QR'), throwsA(isA<ApiFailure>()));
    expect(
      (await CachedAssetsApi(
        remote,
        MemoryInspectionStore(other),
      ).list()).assets,
      isEmpty,
    );
  });
  test('cached record detail never crosses owner or confirmed-authentication boundaries', () async {
    final api = DetailGateway(),
        repository = WorkflowRepository(api, MemoryInspectionStore(owner));
    await repository.detail(RecordKind.inspections, 'cached-inspection');
    api.failure = const ApiFailure('Offline fixture');
    expect(
      (await repository.detail(
        RecordKind.inspections,
        'cached-inspection',
      ))['_fromCache'],
      true,
    );
    await expectLater(
      WorkflowRepository(
        api,
        MemoryInspectionStore(other),
      ).detail(RecordKind.inspections, 'cached-inspection'),
      throwsA(isA<ApiFailure>()),
    );
    api.failure = const ApiFailure('Revoked fixture', status: 401);
    await expectLater(
      repository.detail(RecordKind.inspections, 'cached-inspection'),
      throwsA(isA<ApiFailure>()),
    );
  });
  test('role-specific caches cannot expose former ADMIN data while pending owner work is retained', () async {
    final base = MemoryInspectionStore(owner);
    final admin = RoleScopedInspectionStore(base, 'ADMIN'),
        tech = RoleScopedInspectionStore(base, 'TECHNICIAN');
    await admin.cache('inspections', 'other-inspection', {
      'id': 'other-inspection',
      'technicianId': other,
    });
    await admin.put(record(state: SyncState.draft));
    expect(await tech.cached('inspections'), isEmpty);
    expect((await tech.records()).single.ownerId, owner);
    expect((await admin.cached('inspections')).single['technicianId'], other);
  });
}
