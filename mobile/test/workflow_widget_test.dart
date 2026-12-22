import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:assetcare/core/database/local_record.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/core/storage/evidence_files.dart';
import 'package:assetcare/core/native/draft_storage.dart';
import 'package:assetcare/features/auth/models/app_user.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/features/inspections/inspection_form_screen.dart';
import 'package:assetcare/features/inspections/workflow_screens.dart';
import 'package:assetcare/features/inspections/workflow_repository.dart';
import 'package:assetcare/features/preparation/preparation_provider.dart';
import 'package:assetcare/features/synchronization/sync_provider.dart';
import 'package:assetcare/features/synchronization/sync_screen.dart';

import 'helpers/fake_day2_apis.dart';
import 'workflow_test.dart' as fixtures;

class Gateway extends ApiGateway {
  Gateway() : super(Dio());
  bool fail = false;
  final calls = <String>[];
  Map<String, dynamic> inspection = {
    ...fixtures.record().payload,
    'id': 'server-id',
    'technicianId': fixtures.owner,
    'status': 'PENDING',
    'asset': {
      'name': 'Test pump',
      'assetCode': 'TEST-001',
      'location': 'Fixture location',
    },
    'technician': {'name': 'Test technician'},
    'attachments': <dynamic>[],
  };
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    calls.add('$method $path');
    if (fail) throw const ApiFailure('Fixture service unavailable.');
    if (path.endsWith('/approve')) inspection['status'] = 'APPROVED';
    if (path.endsWith('/reject')) inspection['status'] = 'REJECTED';
    if (path == '/api/inspections') {
      return {
        'data': [inspection],
        'pagination': {'hasNextPage': false},
      };
    }
    if (path == '/api/maintenance') {
      return {
        'data': [],
        'pagination': {'hasNextPage': false},
      };
    }
    if (path == '/api/notifications') {
      return {
        'data': [
          {
            'id': 'notice',
            'title': 'Inspection reviewed',
            'message': 'Open to view review',
            'isRead': false,
            'createdAt': '2026-12-22',
            'inspectionId': 'server-id',
          },
        ],
        'pagination': {'hasNextPage': false},
      };
    }
    return {'inspection': inspection};
  }
}

class PreviewFiles extends EvidenceFiles {
  PreviewFiles() : super(fixtures.owner);
  @override
  Future<Uint8List> read(String id, String name) async => base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAACXBIWXMAAAPoAAAD6AG1e1JrAAAADElEQVQImWNgaHAAAAFEAMFEc7qNAAAAAElFTkSuQmCC',
  );
}

class MixedQueueTransport extends fixtures.Transport {
  MixedQueueTransport(this.failedId);
  final String failedId;
  final Map<String, Map<String, dynamic>> remote = {};
  @override
  Future<Map<String, dynamic>?> reconcile(String id) async => remote[id];
  @override
  Future<Map<String, dynamic>> submit(
    LocalInspection r,
    List<Uint8List> photos,
  ) async {
    if (r.id == failedId) {
      throw const ApiFailure('Storage unavailable', status: 503);
    }
    return remote[r.id] = {
      ...r.payload,
      'id': 'confirmed-fixture',
      'technicianId': r.ownerId,
    };
  }
}

class TransientStorage extends DraftStorage {
  @override
  Future<void> openScope(String owner, String scope) async {}
  @override
  Future<void> closeScope(String scope) async {}
}

Future<void> show(
  WidgetTester tester,
  Widget child, {
  bool admin = true,
  Gateway? gateway,
  SyncProvider? worker,
  LocalInspection? preparedRecord,
}) async {
  final api = gateway ?? Gateway();
  final auth = AuthProvider(FakeAuthApi(), MemoryTokenStore())
    ..status = AuthStatus.authenticated
    ..user = AppUser(
      id: fixtures.owner,
      name: 'Fixture user',
      email: 'fixture@example.invalid',
      role: admin ? UserRole.admin : UserRole.technician,
    );
  final sync =
      worker ??
      SyncProvider(
        store: MemoryInspectionStore(fixtures.owner),
        transport: fixtures.Transport(),
        files: PreviewFiles(),
        authorized: () => true,
        listenConnectivity: false,
      );
  final prep = PreparationProvider(
    fixtures.owner,
    storage: TransientStorage(),
    recoverOnStart: false,
  )..select(testAsset);
  prep.inspection = preparedRecord;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    sync.dispose();
    prep.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: sync),
        ChangeNotifierProvider.value(value: prep),
        Provider<ApiGateway>.value(value: api),
      ],
      child: MaterialApp(home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'inspection list shows backend values and filters; empty maintenance is explicit',
    (tester) async {
      await show(tester, const RecordsScreen(kind: RecordKind.inspections));
      expect(find.text('Test pump'), findsOneWidget);
      expect(find.text('Review status'), findsOneWidget);
      expect(find.textContaining('PENDING'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await show(tester, const RecordsScreen(kind: RecordKind.maintenance));
      expect(find.text('No records match these filters.'), findsOneWidget);
    },
  );
  testWidgets(
    'ADMIN rejects only with meaningful remarks and confirmation, preserving evidence detail',
    (tester) async {
      final gateway = Gateway();
      await show(
        tester,
        const RecordDetailScreen(kind: RecordKind.inspections, id: 'server-id'),
        gateway: gateway,
      );
      await tester.ensureVisible(find.text('Reject inspection'));
      await tester.tap(find.text('Reject inspection'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm'))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextField),
        'Evidence needs another angle',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(gateway.calls, contains('POST /api/inspections/server-id/reject'));
      expect(find.textContaining('Status: REJECTED'), findsOneWidget);
      expect(find.text('Approve inspection'), findsNothing);
    },
  );
  testWidgets('technician details hide ADMIN review actions', (tester) async {
    await show(
      tester,
      const RecordDetailScreen(kind: RecordKind.inspections, id: 'server-id'),
      admin: false,
    );
    expect(find.text('Approve inspection'), findsNothing);
    expect(find.text('Reject inspection'), findsNothing);
  });
  testWidgets(
    'notification tap marks read and loads the authorized related record',
    (tester) async {
      final gateway = Gateway();
      await show(
        tester,
        const RecordsScreen(kind: RecordKind.notifications),
        gateway: gateway,
      );
      await tester.tap(find.text('Inspection reviewed'));
      await tester.pumpAndSettle();
      expect(gateway.calls, contains('PATCH /api/notifications/notice/read'));
      expect(gateway.calls, contains('GET /api/inspections/server-id'));
      expect(find.text('Record details'), findsOneWidget);
    },
  );
  testWidgets(
    'incomplete inspection can save draft but review requires photo and GPS',
    (tester) async {
      final store = MemoryInspectionStore(fixtures.owner);
      final worker = SyncProvider(
        store: store,
        transport: fixtures.Transport(),
        files: PreviewFiles(),
        authorized: () => true,
        listenConnectivity: false,
      );
      await show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const InspectionFormScreen()),
              ),
              child: const Text('Open form'),
            ),
          ),
        ),
        admin: false,
        worker: worker,
      );
      await tester.tap(find.text('Open form'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Review inspection'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Review inspection'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Capture one to three evidence photos.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Save incomplete draft'));
      await tester.tap(find.text('Save incomplete draft'));
      await tester.pumpAndSettle();
      expect(find.text('Saved as draft.'), findsOneWidget);
      final original = (await store.records()).single.id;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open form'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save incomplete draft'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save incomplete draft'));
      await tester.pumpAndSettle();
      expect((await store.records()).single.id, original);
    },
  );
  testWidgets(
    'review displays actual evidence and saving offline queues without false server success',
    (tester) async {
      final row = fixtures.record(state: SyncState.draft)
        ..assetSnapshot = {'name': 'Test pump', 'assetCode': 'TEST-001'};
      final store = MemoryInspectionStore(fixtures.owner),
          api = fixtures.Transport();
      final worker = SyncProvider(
        store: store,
        transport: api,
        files: PreviewFiles(),
        authorized: () => true,
        listenConnectivity: false,
      );
      await show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => InspectionReviewScreen(record: row),
                ),
              ),
              child: const Text('Open review'),
            ),
          ),
        ),
        admin: false,
        worker: worker,
        preparedRecord: row,
      );
      await tester.tap(find.text('Open review'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Test pump'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save Offline'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save Offline'));
      await tester.pumpAndSettle();
      expect((await store.records()).single.state, SyncState.queued);
      expect(api.submissions, 0);
      expect(
        tester
            .element(find.text('Open review'))
            .read<PreparationProvider>()
            .hasDraft,
        false,
      );
      expect(
        find.text('Saved offline. Waiting for synchronization.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'sync center keeps uncertain records locked and shows failed status honestly',
    (tester) async {
      final row = fixtures.record(state: SyncState.retryableFailure)
        ..uncertain = true;
      final store = MemoryInspectionStore(fixtures.owner);
      await store.put(row);
      final worker = SyncProvider(
        store: store,
        transport: fixtures.Transport(),
        files: PreviewFiles(),
        authorized: () => true,
        listenConnectivity: false,
      );
      await worker.refresh();
      await show(tester, const SyncScreen(), admin: false, worker: worker);
      expect(
        find.textContaining('Server persistence is uncertain'),
        findsOneWidget,
      );
      expect(find.text('Discard local copy'), findsNothing);
      expect(find.text('Continue draft'), findsNothing);
      expect(find.text('Retry / reconcile'), findsOneWidget);
    },
  );
  testWidgets(
    'review success is specific to this inspection when another queued record succeeds',
    (tester) async {
      final row = fixtures.record(state: SyncState.draft)
        ..assetSnapshot = {'name': 'Test pump', 'assetCode': 'TEST-001'};
      final store = MemoryInspectionStore(fixtures.owner),
          api = MixedQueueTransport(row.id);
      await store.put(fixtures.record());
      final worker = SyncProvider(
        store: store,
        transport: api,
        files: PreviewFiles(),
        authorized: () => true,
        listenConnectivity: false,
      );
      await show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => InspectionReviewScreen(record: row),
                ),
              ),
              child: const Text('Open review'),
            ),
          ),
        ),
        admin: false,
        worker: worker,
      );
      await tester.tap(find.text('Open review'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Submit Inspection'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Submit Inspection'));
      await tester.pumpAndSettle();
      expect(
        (await store.records()).firstWhere((r) => r.id == row.id).state,
        SyncState.retryableFailure,
      );
      expect(find.text('Submitted successfully.'), findsNothing);
      expect(
        find.text('Saved offline. Waiting for synchronization.'),
        findsOneWidget,
      );
    },
  );
}
