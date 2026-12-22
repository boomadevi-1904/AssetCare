import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../core/database/local_store_io.dart';

/// Separate file from full-stack caches. Business transitions use SQLite transactions.
class DemoDatabase {
  DemoDatabase(this.db);
  final Database db;
  static const adminId = '00000000-0000-4000-8000-000000000001';
  static Future<DemoDatabase> open() async => DemoDatabase(
    await openDatabase(
      '${await getDatabasesPath()}/assetcare-demo-v1.db',
      version: 1,
      onCreate: createSchema,
    ),
  );
  static Future<void> createSchema(Database db, int version) async {
    await SqliteInspectionStore.createSchema(db, version);
    await db.execute(
      'CREATE TABLE demo_records (kind TEXT NOT NULL, id TEXT NOT NULL, document TEXT NOT NULL, PRIMARY KEY(kind,id))',
    );
    // onCreate runs in a transaction; successful creation is the one-time seed marker.
    for (var i = 1; i <= 3; i++) {
      await put(db, 'assets', {
        'id':
            '00000000-0000-4000-8000-${(100 + i).toString().padLeft(12, '0')}',
        'assetCode': 'AC-DEMO-00$i',
        'name': ['Water pump', 'Air conditioner', 'Emergency generator'][i - 1],
        'category': ['Plumbing', 'Electrical', 'Power'][i - 1],
        'location': [
          'Ground floor',
          'First floor office',
          'Service room',
        ][i - 1],
        'description': 'Sample asset for offline learning.',
        'isActive': true,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }

  static Future<List<Map<String, dynamic>>> rows(
    DatabaseExecutor db,
    String kind,
  ) async =>
      (await db.query('demo_records', where: 'kind = ?', whereArgs: [kind]))
          .map(
            (r) => jsonDecode(r['document'] as String) as Map<String, dynamic>,
          )
          .toList();
  static Future<Map<String, dynamic>?> get(
    DatabaseExecutor db,
    String kind,
    String id,
  ) async {
    final result = await db.query(
      'demo_records',
      where: 'kind = ? AND id = ?',
      whereArgs: [kind, id],
    );
    return result.isEmpty
        ? null
        : jsonDecode(result.first['document'] as String)
              as Map<String, dynamic>;
  }

  static Future<void> put(
    DatabaseExecutor db,
    String kind,
    Map<String, dynamic> value,
  ) async {
    await db.insert('demo_records', {
      'kind': kind,
      'id': value['id'],
      'document': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
