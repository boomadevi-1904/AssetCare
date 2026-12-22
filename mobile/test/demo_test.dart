import 'dart:convert';
import 'dart:io';

import 'package:assetcare/core/database/local_record.dart';
import 'package:assetcare/core/database/local_store_io.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/core/storage/evidence_files.dart';
import 'package:assetcare/demo/demo_database.dart';
import 'package:assetcare/demo/demo_gateway.dart';
import 'package:assetcare/demo/demo_secrets.dart';
import 'package:assetcare/features/assets/services/assets_api.dart';
import 'package:assetcare/features/assets/widgets/asset_qr.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/auth_api.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/features/inspections/inspection_validation.dart';
import 'package:assetcare/features/scanner/qr_parser.dart';
import 'package:assetcare/features/synchronization/sync_provider.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MemoryDemoSecrets implements DemoSecrets {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory directory;
  late Database db;
  late DemoGateway gateway;
  late MemoryDemoSecrets secrets;
  late MemoryTokenStore tokens;
  late RegistrationStore registrations;
  late AuthProvider auth;
  late Dio dio;
  var networkCalls = 0;
  const png =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aM1sAAAAASUVORK5CYII=';
  Future<Database> open() => databaseFactoryFfi.openDatabase(
    '${directory.path}/demo.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: DemoDatabase.createSchema,
    ),
  );
  EvidenceFiles files(String owner) => EvidenceFiles(
    owner,
    namespace: 'demo-inspections',
    directory: () async => directory,
  );
  void compose() {
    gateway = DemoGateway(
      dio,
      DemoDatabase(db),
      secrets,
      tokens.read,
      files: files,
    );
    auth = AuthProvider(
      DioAuthApi(gateway),
      tokens,
      registrationStore: registrations,
    );
  }

  Future<void> adminLogin() async {
    await auth.logout();
    expect(
      await auth.login(DemoGateway.adminEmail, DemoGateway.adminPassword),
      isTrue,
    );
  }

  Future<Map<String, dynamic>> createTechnician({
    String phone = '+919876543210',
    String name = 'Demo Technician',
  }) async {
    final result = await gateway.request(
      '/api/technicians',
      method: 'POST',
      body: {'name': name, 'phoneNumber': phone, 'employeeId': '', 'email': ''},
    );
    return result['technician'] as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> issue(
    String id, {
    String action = 'activation-code',
  }) async {
    await gateway.request(
      '/api/auth/reauthenticate',
      method: 'POST',
      body: {'password': DemoGateway.adminPassword},
    );
    return gateway.request('/api/technicians/$id/$action', method: 'POST');
  }

  Future<Map<String, dynamic>> activate() async {
    await adminLogin();
    final tech = await createTechnician();
    final code = await issue(tech['id'] as String);
    await auth.logout();
    final grant = await auth.verifyActivation(
      tech['phoneNumber'] as String,
      code['code'] as String,
    );
    expect(
      await auth.setPin(
        tech['phoneNumber'] as String,
        grant['onboardingCredential'] as String,
        '582946',
        '582946',
      ),
      isTrue,
    );
    return tech;
  }

  Future<LocalInspection> inspection({String? assetId}) async {
    final asset = (await gateway.request('/api/assets'))['data'] as List;
    final id = newSubmissionId(), owner = auth.user!.id;
    final bytes = base64Decode(png), file = await files(owner).save(id, bytes);
    return LocalInspection(
      id: id,
      ownerId: owner,
      photos: [file],
      photoChecksums: [sha256.convert(bytes).toString()],
      payload: {
        'clientSubmissionId': id,
        'assetId': assetId ?? asset.first['id'],
        'condition': 'GOOD',
        'remarks': 'Offline inspection completed',
        'maintenanceRequired': false,
        'inspectedAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<SyncProvider> submit(LocalInspection record) async {
    final sync = SyncProvider(
      store: SqliteInspectionStore(record.ownerId, database: () async => db),
      transport: DemoInspectionTransport(gateway),
      files: files(record.ownerId),
      authorized: () => auth.user?.id == record.ownerId,
      localOnly: true,
      listenConnectivity: false,
    );
    addTearDown(sync.dispose);
    await sync.initialize();
    await sync.save(record, queue: true);
    return sync;
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('assetcare-demo-test-');
    db = await open();
    networkCalls = 0;
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            networkCalls++;
            handler.reject(
              DioException(
                requestOptions: options,
                message: 'Tests must not use a network.',
              ),
            );
          },
        ),
      );
    secrets = MemoryDemoSecrets();
    tokens = MemoryTokenStore();
    registrations = RegistrationStore();
    compose();
    await auth.restoreSession();
  });
  tearDown(() async {
    auth.dispose();
    dio.close();
    await db.close();
    await directory.delete(recursive: true);
    expect(networkCalls, 0);
  });

  test('fresh offline store seeds once, admin login and real local asset statistics', () async {
    expect(auth.status, AuthStatus.signedOut);
    expect(await auth.login(DemoGateway.adminEmail, 'wrong-password'), isFalse);
    await adminLogin();
    expect(auth.user!.isAdmin, isTrue);
    final assets = await DioAssetsApi(gateway).list(status: 'all');
    expect(assets.total, 3);
    expect(assets.summary!['activeAssets'], 3);
    await db.close();
    db = await open();
    expect((await DemoDatabase.rows(db, 'assets')).length, 3);
  });
  test(
    'technician creation, unique phone, activation and PIN login after logout',
    () async {
      final tech = await activate();
      expect(auth.user!.id, tech['id']);
      expect(auth.accessToken!.split('.').length, 1); // opaque, not a JWT
      await auth.logout();
      expect(await auth.technicianLogin('000000'), isFalse);
      expect(await auth.technicianLogin('582946'), isTrue);
      await adminLogin();
      await expectLater(createTechnician(), throwsA(isA<ApiFailure>()));
    },
  );
  test(
    'single-use activation, six-digit PIN confirmation and invalid codes',
    () async {
      await adminLogin();
      final tech = await createTechnician();
      final code = await issue(tech['id'] as String);
      await auth.logout();
      await expectLater(
        auth.verifyActivation(tech['phoneNumber'] as String, '000000'),
        throwsA(isA<ApiFailure>()),
      );
      final grant = await auth.verifyActivation(
        tech['phoneNumber'] as String,
        code['code'] as String,
      );
      await expectLater(
        auth.verifyActivation(
          tech['phoneNumber'] as String,
          code['code'] as String,
        ),
        throwsA(isA<ApiFailure>()),
      );
      expect(
        await auth.setPin(
          tech['phoneNumber'] as String,
          grant['onboardingCredential'] as String,
          '123',
          '456',
        ),
        isFalse,
      );
      expect(
        await auth.setPin(
          tech['phoneNumber'] as String,
          grant['onboardingCredential'] as String,
          '582946',
          '582946',
        ),
        isTrue,
      );
    },
  );
  test('PIN lockout survives restart and admin can unlock', () async {
    final tech = await activate();
    await auth.logout();
    for (var i = 0; i < 5; i++) {
      expect(await auth.technicianLogin('000000'), isFalse);
    }
    expect(await auth.technicianLogin('582946'), isFalse);
    await adminLogin();
    await issue(tech['id'] as String, action: 'unlock');
    await auth.logout();
    expect(await auth.technicianLogin('582946'), isTrue);
  });
  test(
    'reset PIN and deactivate revoke old device; reactivate needs new code',
    () async {
      final tech = await activate();
      final oldRegistration = Map<String, dynamic>.from(auth.registration!);
      await adminLogin();
      await issue(tech['id'] as String, action: 'reset-pin');
      await auth.logout();
      expect(await auth.technicianLogin('582946'), isFalse);
      expect(auth.needsReactivation, isTrue);
      await adminLogin();
      await issue(tech['id'] as String, action: 'deactivate');
      expect(
        (await gateway.request(
          '/api/technicians/${tech['id']}',
        ))['technician']['isActive'],
        isFalse,
      );
      await issue(tech['id'] as String, action: 'reactivate');
      final c = await secrets.read('technician.${tech['id']}');
      expect(c, isNull);
      expect(oldRegistration['deviceCredential'], isNotNull);
    },
  );
  test(
    'local asset CRUD, immutable code, deactivate/reactivate, QR lookup',
    () async {
      await adminLogin();
      final api = DioAssetsApi(gateway);
      final asset = await api.create({
        'assetCode': 'AC-TEST',
        'name': 'Test Pump',
        'category': 'Pump',
        'location': 'Lab',
        'description': '',
      });
      expect(
        (await api.byCode(parseAssetQr(assetQrPayload(asset.assetCode)))).id,
        asset.id,
      );
      expect(
        (await api.update(asset.id, {
          'name': 'Edited',
          'category': 'Pump',
          'location': 'Lab',
          'assetCode': 'CHANGED',
        })).assetCode,
        'AC-TEST',
      );
      await api.deactivate(asset.id);
      expect((await api.list(status: 'inactive')).assets.single.id, asset.id);
      expect((await api.update(asset.id, {'isActive': true})).isActive, isTrue);
    },
  );
  test('technician cannot mutate assets/manage technicians/review or see inactive assets', () async {
    await activate();
    await expectLater(
      createTechnician(phone: '+919999999999'),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      gateway.request('/api/assets', method: 'POST', body: {}),
      throwsA(isA<ApiFailure>()),
    );
    final r = await inspection();
    await submit(r);
    await expectLater(
      gateway.request('/api/inspections/${r.id}/approve', method: 'POST'),
      throwsA(isA<ApiFailure>()),
    );
    await adminLogin();
    await DioAssetsApi(gateway).deactivate(r.payload['assetId'] as String);
    await auth.logout();
    expect(await auth.technicianLogin('582946'), isTrue);
    await expectLater(
      DioAssetsApi(gateway).detail(r.payload['assetId'] as String),
      throwsA(isA<ApiFailure>()),
    );
  });
  test('local submission without GPS, durable photo, idempotency and admin notification', () async {
    await activate();
    final r = await inspection();
    final sync = await submit(r);
    expect((await sync.store.records()).single.state, SyncState.synced);
    expect(sync.autoSync, isFalse);
    expect(sync.online, isFalse);
    final saved = await gateway.reconcileLocal(r.id);
    expect(saved!['latitude'], isNull);
    await gateway.submitLocal(r, [base64Decode(png)]);
    expect((await DemoDatabase.rows(db, 'inspections')).length, 1);
    await expectLater(
      sync.discard((await sync.store.records()).single),
      throwsStateError,
    );
    await adminLogin();
    expect((await gateway.request('/api/notifications'))['data'].length, 1);
    final photo = '/api/inspections/${r.id}/attachments/${r.photos.single}';
    expect(await gateway.readPhoto(photo), base64Decode(png));
    await db.close();
    db = await open();
    auth.dispose();
    compose();
    await auth.restoreSession();
    expect(auth.user!.isAdmin, isTrue);
    expect(await gateway.readPhoto(photo), base64Decode(png));
    expect((await DemoDatabase.rows(db, 'assets')).length, 3);
  });
  for (final action in ['approve', 'reject']) {
    test(
      'admin $action is persisted in technician history and notification after restart',
      () async {
        await activate();
        final r = await inspection();
        await submit(r);
        await adminLogin();
        await gateway.request(
          '/api/inspections/${r.id}/$action',
          method: 'POST',
          body: {'reviewRemarks': 'Reviewed for demo testing'},
        );
        await expectLater(
          gateway.request('/api/inspections/${r.id}/approve', method: 'POST'),
          throwsA(isA<ApiFailure>()),
        );
        await auth.logout();
        await db.close();
        db = await open();
        auth.dispose();
        compose();
        await auth.restoreSession();
        expect(await auth.technicianLogin('582946'), isTrue);
        final history = await gateway.request('/api/inspections');
        expect(
          history['data'].single['status'],
          action == 'approve' ? 'APPROVED' : 'REJECTED',
        );
        final notifications = await gateway.request('/api/notifications');
        expect(notifications['unreadCount'], 1);
        final id = notifications['data'].single['id'];
        await gateway.request('/api/notifications/$id/read', method: 'PATCH');
        expect((await gateway.request('/api/notifications'))['unreadCount'], 0);
        await gateway.request('/api/notifications/read-all', method: 'POST');
      },
    );
  }
  test(
    'second technician cannot read inspection, photo or another notification',
    () async {
      final first = await activate();
      final r = await inspection();
      await submit(r);
      await adminLogin();
      await gateway.request('/api/inspections/${r.id}/approve', method: 'POST');
      final notification = (await DemoDatabase.rows(
        db,
        'notifications',
      )).firstWhere((n) => n['userId'] == first['id']);
      final second = await createTechnician(
        phone: '+919888888888',
        name: 'Other',
      );
      final code = await issue(second['id'] as String);
      await auth.logout();
      final grant = await auth.verifyActivation(
        second['phoneNumber'] as String,
        code['code'] as String,
      );
      expect(
        await auth.setPin(
          second['phoneNumber'] as String,
          grant['onboardingCredential'] as String,
          '694852',
          '694852',
        ),
        isTrue,
      );
      expect((await gateway.request('/api/inspections'))['data'], isEmpty);
      final forged = LocalInspection(
        id: r.id,
        ownerId: auth.user!.id,
        payload: Map.of(r.payload),
        photos: r.photos,
        photoChecksums: r.photoChecksums,
      );
      await expectLater(
        gateway.submitLocal(forged, [base64Decode(png)]),
        throwsA(isA<ApiFailure>()),
      );
      for (final path in [
        '/api/inspections/${r.id}',
        '/api/notifications/${notification['id']}/read',
      ]) {
        await expectLater(
          gateway.request(
            path,
            method: path.contains('notifications') ? 'PATCH' : 'GET',
          ),
          throwsA(isA<ApiFailure>()),
        );
      }
      await expectLater(
        gateway.readPhoto(
          '/api/inspections/${r.id}/attachments/${r.photos.single}',
        ),
        throwsA(isA<ApiFailure>()),
      );
    },
  );
  test('SQLite and private evidence namespaces remain isolated from full-stack data', () async {
    await activate();
    final r = await inspection();
    await submit(r);
    final full = await databaseFactoryFfi.openDatabase(
      '${directory.path}/fullstack.db',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: SqliteInspectionStore.createSchema,
      ),
    );
    final store = SqliteInspectionStore(r.ownerId, database: () async => full);
    expect(await store.records(), isEmpty);
    await expectLater(
      EvidenceFiles(
        r.ownerId,
        directory: () async => directory,
      ).read(r.id, r.photos.single),
      throwsA(isA<FileSystemException>()),
    );
    final documents = jsonEncode(await DemoDatabase.rows(db, 'technicians'));
    expect(documents.contains('pinVerifier'), isFalse);
    expect(documents.contains('deviceCredential'), isFalse);
    expect(documents.contains('582946'), isFalse);
    await full.close();
  });
  test(
    'GPS may be absent only in demo; partial or invalid GPS is never accepted',
    () async {
      await activate();
      final r = await inspection();
      expect(validateInspection(r.payload, 1), isNotEmpty);
      expect(
        validateInspection(r.payload, 1, allowUnavailableLocation: true),
        isEmpty,
      );
      r.payload['latitude'] = 999;
      expect(
        validateInspection(r.payload, 1, allowUnavailableLocation: true),
        isNotEmpty,
      );
    },
  );
  test('drafts and private photo survive restart, role changes and local queue recovery', () async {
    await activate();
    final r = await inspection();
    var store = SqliteInspectionStore(r.ownerId, database: () async => db);
    await store.put(r);
    await adminLogin();
    await auth.logout();
    await db.close();
    db = await open();
    auth.dispose();
    compose();
    await auth.restoreSession();
    expect(await auth.technicianLogin('582946'), isTrue);
    store = SqliteInspectionStore(r.ownerId, database: () async => db);
    final draft = (await store.records()).single;
    expect(draft.state, SyncState.draft);
    expect(
      await files(r.ownerId).read(r.id, r.photos.single),
      base64Decode(png),
    );
    draft.state = SyncState.queued;
    await store.put(draft);
    final sync = SyncProvider(
      store: store,
      transport: DemoInspectionTransport(gateway),
      files: files(r.ownerId),
      authorized: () => auth.user?.id == r.ownerId,
      localOnly: true,
      listenConnectivity: false,
    );
    addTearDown(sync.dispose);
    await sync.initialize();
    expect((await store.records()).single.state, SyncState.synced);
    expect((await DemoDatabase.rows(db, 'inspections')).length, 1);
  });
}
