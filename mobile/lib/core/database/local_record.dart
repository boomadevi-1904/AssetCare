import 'dart:math';

String newSubmissionId() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

enum SyncState {
  draft,
  queued,
  syncing,
  synced,
  retryableFailure,
  actionRequired,
}

class LocalInspection {
  LocalInspection({
    required this.id,
    required this.ownerId,
    required this.payload,
    this.assetSnapshot,
    this.photos = const [],
    this.photoChecksums = const [],
    this.state = SyncState.draft,
    this.attempts = 0,
    this.error,
    this.uncertain = false,
    this.nextAttempt,
    this.server,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().toUtc();
  final String id, ownerId;
  Map<String, dynamic> payload;
  Map<String, dynamic>? assetSnapshot;
  List<String> photos;
  List<String> photoChecksums;
  SyncState state;
  int attempts;
  String? error;
  bool uncertain;
  DateTime? nextAttempt;
  DateTime updatedAt;
  Map<String, dynamic>? server;
  bool get editable => state == SyncState.draft && !uncertain;
  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'payload': payload,
    'assetSnapshot': assetSnapshot,
    'photos': photos,
    'photoChecksums': photoChecksums,
    'state': state.name,
    'attempts': attempts,
    'error': error,
    'uncertain': uncertain,
    'nextAttempt': nextAttempt?.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'server': server,
  };
  factory LocalInspection.fromJson(Map<String, dynamic> j) => LocalInspection(
    id: j['id'] as String,
    ownerId: j['ownerId'] as String,
    payload: Map<String, dynamic>.from(j['payload'] as Map),
    assetSnapshot: j['assetSnapshot'] == null
        ? null
        : Map<String, dynamic>.from(j['assetSnapshot'] as Map),
    photos: (j['photos'] as List).cast<String>(),
    photoChecksums: (j['photoChecksums'] as List? ?? []).cast<String>(),
    state: SyncState.values.byName(j['state'] as String),
    attempts: j['attempts'] as int,
    error: j['error'] as String?,
    uncertain: j['uncertain'] == true,
    nextAttempt: DateTime.tryParse(j['nextAttempt'] as String? ?? ''),
    updatedAt: DateTime.parse(j['updatedAt'] as String),
    server: j['server'] == null
        ? null
        : Map<String, dynamic>.from(j['server'] as Map),
  );
}

abstract class InspectionStore {
  String get ownerId;
  bool get persistent;
  Future<List<LocalInspection>> records();
  Future<void> put(LocalInspection record);
  Future<void> remove(String id);
  Future<void> cache(String kind, String key, Map<String, dynamic> value);
  Future<List<Map<String, dynamic>>> cached(String kind);
}

// Pending work remains owned by the stable user UUID, while previously
// privileged cached screens never become a technician cache after a role change.
class RoleScopedInspectionStore implements InspectionStore {
  RoleScopedInspectionStore(this.delegate, this.role) {
    if (!['ADMIN', 'TECHNICIAN'].contains(role)) {
      throw ArgumentError('Invalid cache role.');
    }
  }
  final InspectionStore delegate;
  final String role;
  @override
  String get ownerId => delegate.ownerId;
  @override
  bool get persistent => delegate.persistent;
  @override
  Future<List<LocalInspection>> records() => delegate.records();
  @override
  Future<void> put(LocalInspection record) => delegate.put(record);
  @override
  Future<void> remove(String id) => delegate.remove(id);
  @override
  Future<void> cache(String kind, String key, Map<String, dynamic> value) =>
      delegate.cache('$role:$kind', key, value);
  @override
  Future<List<Map<String, dynamic>>> cached(String kind) =>
      delegate.cached('$role:$kind');
}

class MemoryInspectionStore implements InspectionStore {
  MemoryInspectionStore(this.ownerId);
  @override
  final String ownerId;
  @override
  bool get persistent => false;
  final Map<String, Map<String, dynamic>> _rows = {};
  final Map<String, Map<String, Map<String, dynamic>>> _cache = {};
  @override
  Future<List<LocalInspection>> records() async =>
      _rows.values.map(LocalInspection.fromJson).toList();
  @override
  Future<void> put(LocalInspection record) async {
    if (record.ownerId != ownerId) throw StateError('Wrong local owner.');
    _rows[record.id] = record.toJson();
  }

  @override
  Future<void> remove(String id) async => _rows.remove(id);
  @override
  Future<void> cache(
    String kind,
    String key,
    Map<String, dynamic> value,
  ) async {
    (_cache[kind] ??= {})[key] = value;
  }

  @override
  Future<List<Map<String, dynamic>>> cached(String kind) async =>
      _cache[kind]?.values.toList() ?? [];
}
