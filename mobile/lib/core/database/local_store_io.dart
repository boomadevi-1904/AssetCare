import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'local_record.dart';

InspectionStore createInspectionStore(String ownerId) =>
    SqliteInspectionStore(ownerId);

class SqliteInspectionStore implements InspectionStore {
  SqliteInspectionStore(this.ownerId, {Future<Database> Function()? database})
    : _database = database ?? _open;
  @override
  final String ownerId;
  @override
  bool get persistent => true;
  final Future<Database> Function() _database;
  static Future<Database>? _connection;
  static Future<Database> _open() =>
      _connection ??= _connect().catchError((Object error) {
        _connection = null;
        throw error;
      });
  static Future<Database> _connect() async => openDatabase(
    '${await getDatabasesPath()}/assetcare-v1.db',
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: createSchema,
  );
  static Future<void> createSchema(Database db, int version) async {
    await db.execute(
      'CREATE TABLE pending_submissions (owner_id TEXT NOT NULL, id TEXT NOT NULL, state TEXT NOT NULL, document TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY(owner_id,id))',
    );
    await db.execute(
      'CREATE INDEX pending_owner_state ON pending_submissions(owner_id,state,updated_at)',
    );
    await db.execute(
      'CREATE TABLE cached_records (owner_id TEXT NOT NULL, kind TEXT NOT NULL, id TEXT NOT NULL, document TEXT NOT NULL, updated_at TEXT NOT NULL, PRIMARY KEY(owner_id,kind,id))',
    );
  }

  @override
  Future<List<LocalInspection>> records() async {
    final rows = await (await _database()).query(
      'pending_submissions',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (r) => LocalInspection.fromJson(
            jsonDecode(r['document'] as String) as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  @override
  Future<void> put(LocalInspection record) async {
    if (record.ownerId != ownerId) throw StateError('Wrong local owner.');
    await (await _database()).insert('pending_submissions', {
      'owner_id': ownerId,
      'id': record.id,
      'state': record.state.name,
      'document': jsonEncode(record.toJson()),
      'updated_at': record.updatedAt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> remove(String id) async => (await _database()).delete(
    'pending_submissions',
    where: 'owner_id = ? AND id = ?',
    whereArgs: [ownerId, id],
  );
  @override
  Future<void> cache(
    String kind,
    String key,
    Map<String, dynamic> value,
  ) async => (await _database()).insert('cached_records', {
    'owner_id': ownerId,
    'kind': kind,
    'id': key,
    'document': jsonEncode(value),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  @override
  Future<List<Map<String, dynamic>>> cached(String kind) async {
    final rows = await (await _database()).query(
      'cached_records',
      where: 'owner_id = ? AND kind = ?',
      whereArgs: [ownerId, kind],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map((r) => jsonDecode(r['document'] as String) as Map<String, dynamic>)
        .toList();
  }
}
