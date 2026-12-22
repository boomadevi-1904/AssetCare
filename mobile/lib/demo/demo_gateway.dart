import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../core/database/local_record.dart';
import '../core/network/api_gateway.dart';
import '../core/storage/evidence_files.dart';
import '../features/inspections/inspection_validation.dart';
import '../features/inspections/inspections_api.dart';
import 'demo_database.dart';
import 'demo_secrets.dart';

/// Local adapter for the existing screens. No request is delegated to Dio.
class DemoGateway extends ApiGateway {
  DemoGateway(
    super.dio,
    this.database,
    this.secrets,
    this.token, {
    EvidenceFiles Function(String)? files,
  }) : files =
           files ??
           ((owner) => EvidenceFiles(owner, namespace: 'demo-inspections'));
  final DemoDatabase database;
  final DemoSecrets secrets;
  final Future<String?> Function() token;
  final EvidenceFiles Function(String) files;
  static const adminEmail = 'admin@assetcare.demo';
  static const adminPassword = 'DemoAdmin@123'; // Public, demo-only credential.
  static const admin = <String, dynamic>{
    'id': DemoDatabase.adminId,
    'name': 'Demo Administrator',
    'email': adminEmail,
    'role': 'ADMIN',
    'isActive': true,
  };
  String get now => DateTime.now().toUtc().toIso8601String();
  String _random() =>
      base64UrlEncode(List.generate(32, (_) => Random.secure().nextInt(256)));
  String _phone(Object? value) =>
      value.toString().replaceAll(RegExp(r'[ ()-]'), '');
  Never _fail(String message, [int status = 400]) =>
      throw ApiFailure(message, status: status);
  Future<Map<String, dynamic>> _get(
    DatabaseExecutor db,
    String kind,
    String id,
  ) async =>
      await DemoDatabase.get(db, kind, id) ?? _fail('Record unavailable.', 404);
  Future<Map<String, dynamic>> _credentials(String id) async {
    final value = await secrets.read('technician.$id');
    return value == null ? {} : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> _credentialsPut(String id, Map<String, dynamic> value) =>
      secrets.write('technician.$id', jsonEncode(value));
  Future<Map<String, dynamic>> _user() async {
    final current = await token();
    final session = await secrets.read('session');
    if (current == null || session == null) _fail('Please sign in.', 401);
    final saved = jsonDecode(session) as Map<String, dynamic>;
    if (saved['token'] != current) _fail('Please sign in again.', 401);
    if (saved['userId'] == DemoDatabase.adminId) return Map.of(admin);
    final user = await _get(
      database.db,
      'technicians',
      saved['userId'] as String,
    );
    final credentials = await _credentials(user['id'] as String);
    if (user['isActive'] != true ||
        user['onboardingStatus'] != 'ACTIVE' ||
        credentials['deviceId'] != saved['deviceId']) {
      throw const ApiFailure(
        'Access changed. Ask ADMIN for a new activation code.',
        status: 401,
        code: 'REACTIVATION_REQUIRED',
      );
    }
    return {...user, 'deviceId': credentials['deviceId']};
  }

  void _admin(Map user) {
    if (user['role'] != 'ADMIN') _fail('Administrator access required.', 403);
  }

  Future<Map<String, dynamic>> _session(
    Map<String, dynamic> user, {
    String? deviceId,
  }) async {
    final opaque = _random();
    await secrets.write(
      'session',
      jsonEncode({'token': opaque, 'userId': user['id'], 'deviceId': deviceId}),
    );
    return {
      'accessToken': opaque,
      'user': {...user, 'deviceId': ?deviceId},
    };
  }

  Future<void> _password(Map<String, dynamic> body) async {
    if (body['password'] != adminPassword) {
      _fail('Incorrect demo administrator password.', 401);
    }
    await secrets.write('reauth', now);
  }

  Future<void> _recent() async {
    final at = DateTime.tryParse(await secrets.read('reauth') ?? '');
    if (at == null ||
        DateTime.now().difference(at) > const Duration(minutes: 5)) {
      _fail('Confirm the demo administrator password again.', 403);
    }
  }

  Map<String, dynamic> _page(
    List<Map<String, dynamic>> rows,
    Map<String, dynamic> query,
  ) {
    final page = max(1, int.tryParse('${query['page']}') ?? 1);
    final size = (int.tryParse('${query['pageSize']}') ?? 20).clamp(1, 100);
    return {
      'data': rows.skip((page - 1) * size).take(size).toList(),
      'pagination': {
        'total': rows.length,
        'hasNextPage': page * size < rows.length,
      },
    };
  }

  bool _search(Map row, Object? query) =>
      query == null ||
      jsonEncode(row)
          .toLowerCase()
          .contains(query.toString().trim().toLowerCase());

  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    final b = body ?? <String, dynamic>{}, q = query ?? <String, dynamic>{};
    final parts = Uri.parse(path).pathSegments
        .map(Uri.decodeComponent)
        .toList();
    if (path == '/api/auth/login' && method == 'POST') {
      if (b['email'] != adminEmail || b['password'] != adminPassword) {
        _fail('Invalid demo email or password.', 401);
      }
      await secrets.remove('reauth');
      return _session(Map.of(admin));
    }
    if (path.startsWith('/api/auth/technician/') &&
        method == 'POST' &&
        parts.last != 'deregister') {
      return _onboarding(parts.last, b);
    }
    final user = await _user();
    if (path == '/api/auth/me') return {'user': user};
    if (path == '/api/auth/logout' && method == 'POST') {
      await secrets.remove('session');
      await secrets.remove('reauth');
      return {};
    }
    if (path == '/api/auth/reauthenticate' && method == 'POST') {
      _admin(user);
      await _password(b);
      return {};
    }
    if (path == '/api/auth/technician/deregister' && method == 'POST') {
      if (user['role'] != 'TECHNICIAN') {
        _fail('Technician access required.', 403);
      }
      await secrets.remove('technician.${user['id']}');
      await DemoDatabase.put(database.db, 'technicians', {
        ...user,
        'onboardingStatus': 'RESET_REQUIRED',
        'deviceId': null,
      });
      return {};
    }
    if (parts.length < 2) _fail('Action unavailable.', 404);
    switch (parts[1]) {
      case 'assets':
        return _assets(user, parts.skip(2).toList(), method, b, q);
      case 'technicians':
        _admin(user);
        return _technicians(parts.skip(2).toList(), method, b, q);
      case 'inspections':
        return _inspections(user, parts.skip(2).toList(), method, b, q);
      case 'notifications':
        return _notifications(user, parts.skip(2).toList(), method, q);
      case 'dashboard':
        return _dashboard(user);
      default:
        _fail('This action is available in full-stack mode only.', 404);
    }
  }

  Future<Map<String, dynamic>> _onboarding(
    String action,
    Map<String, dynamic> b,
  ) async {
    final users = await DemoDatabase.rows(database.db, 'technicians');
    if (action == 'verify-activation') {
      final user = users
          .where(
            (u) =>
                u['phoneNumber'] == _phone(b['phoneNumber']) &&
                u['isActive'] == true,
          )
          .firstOrNull;
      if (user == null) _fail('Invalid or expired activation code.', 401);
      final c = await _credentials(user['id'] as String);
      if (c['code'] == null ||
          c['code'] != b['code'] ||
          DateTime.parse(c['expiresAt'] as String).isBefore(DateTime.now())) {
        _fail('Invalid or expired activation code.', 401);
      }
      final grant = _random();
      final id = user['id'] as String;
      await _credentialsPut(id, {...c, 'code': null, 'grant': grant});
      await secrets.write('onboarding', id);
      return {'onboardingCredential': grant};
    }
    if (action == 'set-pin') {
      final id = await secrets.read('onboarding');
      if (id == null) _fail('Verify a new activation code.', 401);
      final user = await _get(database.db, 'technicians', id),
          c = await _credentials(id);
      if (user['isActive'] != true ||
          c['grant'] == null ||
          c['grant'] != b['onboardingCredential'] ||
          DateTime.parse(c['expiresAt'] as String).isBefore(DateTime.now())) {
        _fail('Activation expired. Ask ADMIN for a new code.', 401);
      }
      final pin = b['pin'] as String? ?? '';
      if (!RegExp(r'^\d{6}$').hasMatch(pin) || pin != b['confirmation']) {
        _fail('Enter six digits and matching confirmation.');
      }
      final salt = _random(),
          device = newSubmissionId(),
          credential = _random();
      await _credentialsPut(id, {
        'salt': salt,
        'pinVerifier': sha256.convert(utf8.encode('$salt:$pin')).toString(),
        'deviceId': device,
        'deviceCredential': credential,
      });
      final updated = {
        ...user,
        'onboardingStatus': 'ACTIVE',
        'failedPins': 0,
        'lockedUntil': null,
        'registeredAt': now,
      };
      await DemoDatabase.put(database.db, 'technicians', updated);
      await secrets.remove('onboarding');
      return {
        ...await _session(updated, deviceId: device),
        'device': {'id': device},
        'deviceCredential': credential,
      };
    }
    if (action == 'pin-login') {
      final user = users
          .where((u) => u['phoneNumber'] == _phone(b['phoneNumber']))
          .firstOrNull;
      if (user == null) _fail('Invalid PIN or registration.', 401);
      final c = await _credentials(user['id'] as String);
      if (user['isActive'] != true ||
          user['onboardingStatus'] != 'ACTIVE' ||
          c['deviceId'] == null ||
          c['deviceId'] != b['deviceId'] ||
          c['deviceCredential'] != b['deviceCredential']) {
        throw const ApiFailure(
          'Ask ADMIN for a new activation code.',
          status: 401,
          code: 'REACTIVATION_REQUIRED',
        );
      }
      if (DateTime.tryParse(user['lockedUntil'] as String? ?? '')
              ?.isAfter(DateTime.now()) ??
          false) {
        _fail(
          'PIN temporarily locked. Retry in five minutes or ask ADMIN to unlock.',
          423,
        );
      }
      final verifier = sha256
          .convert(utf8.encode('${c['salt']}:${b['pin']}'))
          .toString();
      if (verifier != c['pinVerifier']) {
        final failed = (user['failedPins'] as int? ?? 0) + 1;
        await DemoDatabase.put(database.db, 'technicians', {
          ...user,
          'failedPins': failed,
          if (failed >= 5)
            'lockedUntil': DateTime.now()
                .add(const Duration(minutes: 5))
                .toUtc()
                .toIso8601String(),
        });
        _fail('Incorrect PIN.', 401);
      }
      await DemoDatabase.put(database.db, 'technicians', {
        ...user,
        'failedPins': 0,
        'lockedUntil': null,
      });
      return _session(user, deviceId: c['deviceId'] as String);
    }
    _fail('Action unavailable.', 404);
  }

  Future<Map<String, dynamic>> _technicians(
    List<String> parts,
    String method,
    Map<String, dynamic> b,
    Map<String, dynamic> q,
  ) async {
    final db = database.db;
    final all = await DemoDatabase.rows(db, 'technicians');
    if (parts.isEmpty && method == 'GET') {
      final status = q['status'] ?? 'all';
      final rows = all
          .where(
            (u) =>
                _search(u, q['search']) &&
                (status == 'all' ||
                    (status == 'active'
                        ? u['isActive'] == true
                        : status == 'inactive'
                        ? u['isActive'] == false
                        : u['onboardingStatus'] == status)),
          )
          .toList();
      return {
        ..._page(rows, q),
        'summary': {
          'totalTechnicians': all.length,
          'activeTechnicians': all.where((u) => u['isActive'] == true).length,
          'pendingActivation': all
              .where((u) => u['onboardingStatus'] != 'ACTIVE')
              .length,
        },
      };
    }
    if (parts.isEmpty && method == 'POST' ||
        parts.length == 1 && method == 'PATCH') {
      if (method == 'PATCH') await _recent();
      final phone = _phone(b['phoneNumber']);
      if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone) ||
          (b['name'] as String? ?? '').trim().isEmpty) {
        _fail('Enter a name and international phone number.');
      }
      final id = parts.isEmpty ? newSubmissionId() : parts.first;
      if (all.any(
        (u) =>
            u['id'] != id &&
            (u['phoneNumber'] == phone ||
                (b['employeeId'] != '' &&
                    b['employeeId'] != null &&
                    u['employeeId'] == b['employeeId'])),
      )) {
        _fail('Phone or employee ID already exists.', 409);
      }
      final previous = parts.isEmpty
          ? <String, dynamic>{
              'id': id,
              'role': 'TECHNICIAN',
              'isActive': true,
              'onboardingStatus': 'PENDING_ACTIVATION',
              'createdAt': now,
            }
          : await _get(db, 'technicians', id);
      final value = {
        ...previous,
        for (final key in ['name', 'email', 'employeeId']) key: b[key] ?? '',
        'phoneNumber': phone,
      };
      await DemoDatabase.put(db, 'technicians', value);
      return {'technician': value};
    }
    if (parts.isEmpty) _fail('Action unavailable.', 404);
    final user = await _get(db, 'technicians', parts.first), id = parts.first;
    if (parts.length == 1 && method == 'GET') return {'technician': user};
    final c = await _credentials(id);
    if (parts.length == 2 && parts[1] == 'devices' && method == 'GET') {
      return {
        'devices': [
          if (c['deviceId'] != null)
            {
              'id': c['deviceId'],
              'deviceName': 'Local demo device',
              'platform': 'android',
              'isActive': true,
              'registeredAt': user['registeredAt'],
            },
        ],
      };
    }
    if (method != 'POST') _fail('Action unavailable.', 404);
    await _recent();
    final action = parts[1];
    if (['activation-code', 'reset-pin'].contains(action)) {
      if (user['isActive'] != true) _fail('Reactivate this technician first.');
      final code = (100000 + Random.secure().nextInt(900000)).toString();
      final expires = DateTime.now()
          .add(const Duration(hours: 24))
          .toUtc()
          .toIso8601String();
      await _credentialsPut(id, {'code': code, 'expiresAt': expires});
      await DemoDatabase.put(db, 'technicians', {
        ...user,
        'onboardingStatus': action == 'reset-pin'
            ? 'RESET_REQUIRED'
            : 'PENDING_ACTIVATION',
        'failedPins': 0,
        'lockedUntil': null,
      });
      return {
        'code': code,
        'phoneNumber': user['phoneNumber'],
        'technicianName': user['name'],
        'expiresAt': expires,
      };
    }
    if (action == 'unlock') {
      await DemoDatabase.put(db, 'technicians', {
        ...user,
        'failedPins': 0,
        'lockedUntil': null,
      });
    } else if (action == 'deactivate' ||
        action == 'reactivate' ||
        action == 'devices' && parts.last == 'revoke') {
      await secrets.remove('technician.$id');
      await DemoDatabase.put(db, 'technicians', {
        ...user,
        'isActive': action != 'deactivate',
        'onboardingStatus': 'RESET_REQUIRED',
        'failedPins': 0,
        'lockedUntil': null,
      });
    } else {
      _fail('Action unavailable.', 404);
    }
    return {};
  }

  Future<Map<String, dynamic>> _assets(
    Map<String, dynamic> user,
    List<String> parts,
    String method,
    Map<String, dynamic> b,
    Map<String, dynamic> q,
  ) async {
    final db = database.db, admin = user['role'] == 'ADMIN';
    final all = await DemoDatabase.rows(db, 'assets');
    if (parts.isEmpty && method == 'GET') {
      final status = admin ? q['status'] ?? 'active' : 'active';
      final rows = all
          .where(
            (a) =>
                (status == 'all' || a['isActive'] == (status == 'active')) &&
                _search(a, q['search']) &&
                (q['category'] == null ||
                    q['category'] == '' ||
                    q['category'] == a['category']),
          )
          .toList();
      return {
        ..._page(rows, q),
        'filters': {
          'categories': all
              .where((a) => admin || a['isActive'] == true)
              .map((a) => a['category'])
              .toSet()
              .toList(),
        },
        'summary': {
          'totalAssets': all.length,
          'activeAssets': all.where((a) => a['isActive'] == true).length,
          'inactiveAssets': all.where((a) => a['isActive'] != true).length,
        },
      };
    }
    if (parts.isNotEmpty && method == 'GET') {
      final asset = parts.first == 'code' && parts.length == 2
          ? all.where((a) => a['assetCode'] == parts[1]).firstOrNull
          : all.where((a) => a['id'] == parts.first).firstOrNull;
      if (asset == null || !admin && asset['isActive'] != true) {
        _fail('Asset unavailable.', 404);
      }
      return {'asset': asset};
    }
    _admin(user);
    if (parts.isEmpty && method == 'POST' ||
        parts.length == 1 && method == 'PATCH') {
      final previous = parts.isEmpty
          ? <String, dynamic>{
              'id': newSubmissionId(),
              'assetCode': b['assetCode'],
              'isActive': true,
              'createdAt': now,
            }
          : await _get(db, 'assets', parts.first);
      final merged = {...previous, ...b};
      for (final key in ['name', 'category', 'location']) {
        if ((merged[key] as String? ?? '').trim().isEmpty) _fail('Enter $key.');
      }
      if (parts.isEmpty &&
          (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,63}$')
                  .hasMatch('${b['assetCode']}') ||
              all.any((a) => a['assetCode'] == b['assetCode']))) {
        _fail(
          'Use a unique asset code with letters, digits, hyphens or underscores.',
          409,
        );
      }
      final value = {
        ...previous,
        for (final key in ['name', 'category', 'location', 'description'])
          key: merged[key],
        if (b['isActive'] is bool) 'isActive': b['isActive'],
      };
      await DemoDatabase.put(db, 'assets', value);
      return {'asset': value};
    }
    if (parts.length == 1 && method == 'DELETE') {
      final asset = {
        ...await _get(db, 'assets', parts.first),
        'isActive': false,
      };
      await DemoDatabase.put(db, 'assets', asset);
      return {'asset': asset};
    }
    _fail('Action unavailable.', 404);
  }

  Future<Map<String, dynamic>> _inspections(
    Map<String, dynamic> user,
    List<String> parts,
    String method,
    Map<String, dynamic> b,
    Map<String, dynamic> q,
  ) async {
    if (parts.isEmpty && method == 'GET') {
      final rows =
          (await DemoDatabase.rows(database.db, 'inspections'))
              .where(
                (r) =>
                    (user['role'] == 'ADMIN' ||
                        r['technicianId'] == user['id']) &&
                    _search(r, q['search']) &&
                    q.entries.every((e) {
                      if (['page', 'pageSize', 'search'].contains(e.key)) {
                        return true;
                      }
                      if (e.key == 'from' || e.key == 'to') {
                        return e.key == 'from'
                            ? (r['inspectedAt'] as String).compareTo(
                                    e.value.toString(),
                                  ) >=
                                  0
                            : (r['inspectedAt'] as String).compareTo(
                                    e.value.toString(),
                                  ) <=
                                  0;
                      }
                      return '${r[e.key]}' == '${e.value}';
                    }),
              )
              .toList()
            ..sort(
              (a, b) => (b['submittedAt'] as String).compareTo(
                a['submittedAt'] as String,
              ),
            );
      return _page(rows, q);
    }
    if (parts.isEmpty) _fail('Action unavailable.', 404);
    final r = await _get(database.db, 'inspections', parts.first);
    if (user['role'] != 'ADMIN' && r['technicianId'] != user['id']) {
      _fail('Inspection unavailable.', 403);
    }
    if (parts.length == 1 && method == 'GET') return {'inspection': r};
    _admin(user);
    if (parts.length != 2 ||
        method != 'POST' ||
        !['approve', 'reject'].contains(parts.last)) {
      _fail('Action unavailable.', 404);
    }
    final remarks = (b['remarks'] ?? b['reviewRemarks'] ?? '')
        .toString()
        .trim();
    if (parts.last == 'reject' && remarks.length < 10) {
      _fail('Give a rejection reason of at least 10 characters.');
    }
    return database.db.transaction((tx) async {
      final current = await _get(tx, 'inspections', parts.first);
      if (current['status'] != 'PENDING') {
        _fail('Inspection has already been reviewed.', 409);
      }
      final updated = {
        ...current,
        'status': parts.last == 'approve' ? 'APPROVED' : 'REJECTED',
        'reviewRemarks': remarks,
        'reviewer': admin,
        'reviewedAt': now,
      };
      await DemoDatabase.put(tx, 'inspections', updated);
      await _notify(
        tx,
        r['technicianId'] as String,
        r['id'] as String,
        'Inspection ${updated['status']}',
        remarks.isEmpty ? 'Your inspection has been approved.' : remarks,
      );
      return {'inspection': updated};
    });
  }

  Future<void> _notify(
    DatabaseExecutor db,
    String owner,
    String inspection,
    String title,
    String message,
  ) => DemoDatabase.put(db, 'notifications', {
    'id': newSubmissionId(),
    'userId': owner,
    'inspectionId': inspection,
    'title': title,
    'message': message,
    'isRead': false,
    'createdAt': now,
  });
  Future<Map<String, dynamic>> _notifications(
    Map<String, dynamic> user,
    List<String> parts,
    String method,
    Map<String, dynamic> q,
  ) async {
    final all =
        (await DemoDatabase.rows(
          database.db,
          'notifications',
        )).where((r) => r['userId'] == user['id']).toList()..sort(
          (a, b) =>
              (b['createdAt'] as String).compareTo(a['createdAt'] as String),
        );
    if (parts.isEmpty && method == 'GET') {
      return {
        ..._page(all, q),
        'unreadCount': all.where((r) => r['isRead'] != true).length,
      };
    }
    if (parts.length == 1 && parts.first == 'read-all' && method == 'POST' ||
        parts.length == 2 && parts.last == 'read' && method == 'PATCH') {
      if (parts.length == 2 && !all.any((r) => r['id'] == parts.first)) {
        _fail('Notification unavailable.', 404);
      }
      await database.db.transaction((tx) async {
        for (final r in all.where(
          (r) => parts.first == 'read-all' || r['id'] == parts.first,
        )) {
          await DemoDatabase.put(tx, 'notifications', {...r, 'isRead': true});
        }
      });
      return {};
    }
    _fail('Action unavailable.', 404);
  }

  Future<Map<String, dynamic>> _dashboard(Map<String, dynamic> user) async {
    final inspections =
        (await _inspections(user, [], 'GET', {}, {'pageSize': 100}))['data']
            as List;
    // Compute over all visible records, independent of screen pagination.
    final all = (await DemoDatabase.rows(database.db, 'inspections'))
        .where(
          (r) => user['role'] == 'ADMIN' || r['technicianId'] == user['id'],
        )
        .toList();
    Map<String, int> groups(String key) {
      final g = <String, int>{};
      for (final r in all) {
        final k = r[key] as String;
        g[k] = (g[k] ?? 0) + 1;
      }
      return g;
    }

    return {
      'generatedAt': now,
      'summary': {
        'inspections': all.length,
        'pendingReview': all.where((r) => r['status'] == 'PENDING').length,
        'approved': all.where((r) => r['status'] == 'APPROVED').length,
        'rejected': all.where((r) => r['status'] == 'REJECTED').length,
        'maintenanceRequired': all
            .where((r) => r['maintenanceRequired'] == true)
            .length,
      },
      'conditions': groups('condition'),
      'reviews': groups('status'),
      'maintenance': <String, int>{},
      'recentInspections': inspections.take(5).toList(),
    };
  }

  Future<Map<String, dynamic>?> reconcileLocal(String id) async {
    final user = await _user();
    final record = await DemoDatabase.get(database.db, 'inspections', id);
    if (record != null && record['technicianId'] != user['id']) {
      _fail('Inspection belongs to another technician.', 403);
    }
    return record;
  }

  Future<Map<String, dynamic>> submitLocal(
    LocalInspection record,
    List<Uint8List> photos,
  ) async {
    final user = await _user();
    if (user['role'] != 'TECHNICIAN' || record.ownerId != user['id']) {
      _fail('Sign in as the inspection owner.', 403);
    }
    final errors = validateInspection(
      record.payload,
      photos.length,
      allowUnavailableLocation: true,
    );
    if (errors.isNotEmpty) _fail(errors.join('\n'));
    if (photos.length != record.photos.length) _fail('Evidence is incomplete.');
    return database.db.transaction((tx) async {
      final existing = await DemoDatabase.get(tx, 'inspections', record.id);
      if (existing != null) {
        if (existing['technicianId'] != user['id']) {
          _fail('Inspection belongs to another technician.', 403);
        }
        for (final key in [
          'assetId',
          'condition',
          'remarks',
          'maintenanceRequired',
          'inspectedAt',
          'latitude',
          'longitude',
          'locationAccuracy',
          'locationCapturedAt',
        ]) {
          if (existing[key] != record.payload[key]) {
            _fail(
              'This submission identifier already contains different evidence.',
              409,
            );
          }
        }
        final checksums = photos
            .map((p) => sha256.convert(p).toString())
            .toList();
        final previous = (existing['attachments'] as List)
            .map((a) => a['checksum'])
            .toList();
        if (jsonEncode(checksums) != jsonEncode(previous)) {
          _fail(
            'This submission identifier already contains different photos.',
            409,
          );
        }
        return existing;
      }
      final asset = await _get(
        tx,
        'assets',
        record.payload['assetId'] as String,
      );
      if (asset['isActive'] != true) _fail('Asset was deactivated.', 422);
      final value = <String, dynamic>{
        ...record.payload,
        'id': record.id,
        'clientSubmissionId': record.id,
        'technicianId': user['id'],
        'technician': user,
        'asset': asset,
        'status': 'PENDING',
        'submittedAt': now,
        'attachments': [
          for (var i = 0; i < photos.length; i++)
            {
              'id': record.photos[i],
              'checksum': sha256.convert(photos[i]).toString(),
            },
        ],
      };
      await DemoDatabase.put(tx, 'inspections', value);
      await _notify(
        tx,
        DemoDatabase.adminId,
        record.id,
        'New inspection',
        '${user['name']} submitted an inspection for ${asset['name']}.',
      );
      return value;
    });
  }

  @override
  Future<Uint8List> readPhoto(String path) async {
    final user = await _user(), parts = Uri.parse(path).pathSegments;
    if (parts.length != 5 ||
        parts[1] != 'inspections' ||
        parts[3] != 'attachments') {
      _fail('Photo unavailable.', 404);
    }
    final r = await _get(database.db, 'inspections', parts[2]);
    if (user['role'] != 'ADMIN' && r['technicianId'] != user['id']) {
      _fail('Photo access denied.', 403);
    }
    if (!(r['attachments'] as List).any((a) => a['id'] == parts[4])) {
      _fail('Photo unavailable.', 404);
    }
    return files(r['technicianId'] as String).read(r['id'] as String, parts[4]);
  }
}

class DemoInspectionTransport implements InspectionTransport {
  DemoInspectionTransport(this.gateway);
  final DemoGateway gateway;
  @override
  Future<void> authorize() async {
    await gateway.request('/api/auth/me');
  }

  @override
  Future<Map<String, dynamic>?> reconcile(String id) =>
      gateway.reconcileLocal(id);
  @override
  Future<Map<String, dynamic>> submit(
    LocalInspection record,
    List<Uint8List> photos,
  ) => gateway.submitLocal(record, photos);
}
