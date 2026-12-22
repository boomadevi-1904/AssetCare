import '../../core/database/local_record.dart';
import '../../core/network/api_gateway.dart';

enum RecordKind { inspections, maintenance, notifications }

class WorkflowPage {
  WorkflowPage(this.rows, this.hasMore, {this.cached = false});
  final List<Map<String, dynamic>> rows;
  final bool hasMore, cached;
}

class WorkflowRepository {
  WorkflowRepository(this.api, this.store);
  final ApiGateway api;
  final InspectionStore store;
  Future<WorkflowPage> list(RecordKind kind, Map<String, dynamic> query) async {
    try {
      final result = await api.request('/api/${kind.name}', query: query);
      final rows = (result['data'] as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      for (final row in rows) {
        await store.cache(kind.name, row['id'] as String, row);
      }
      return WorkflowPage(
        rows,
        (result['pagination'] as Map)['hasNextPage'] == true,
      );
    } on ApiFailure catch (error) {
      if (error.status != null && error.status != 503) rethrow;
      final rows = await store.cached(kind.name);
      final filtered = rows
          .where(
            (r) => query.entries.every((q) {
              if (['page', 'pageSize'].contains(q.key)) return true;
              if (q.key == 'search') {
                return '${r['asset']} ${r['technician']}'
                    .toLowerCase()
                    .contains(q.value.toString().toLowerCase());
              }
              if (q.key == 'from' || q.key == 'to') {
                final at = DateTime.tryParse(r['inspectedAt'] as String? ?? '');
                final bound = DateTime.tryParse(q.value.toString());
                return at != null &&
                    bound != null &&
                    (q.key == 'from'
                        ? !at.isBefore(bound)
                        : !at.isAfter(bound));
              }
              return r[q.key].toString() == q.value.toString();
            }),
          )
          .toList();
      return WorkflowPage(filtered, false, cached: true);
    }
  }

  Future<Map<String, dynamic>> detail(RecordKind kind, String id) async {
    final key = kind == RecordKind.inspections ? 'inspection' : 'maintenance';
    try {
      final response = await api.request('/api/${kind.name}/$id');
      final record = response[key] as Map<String, dynamic>;
      await store.cache(kind.name, id, record);
      return record;
    } on ApiFailure catch (error) {
      if (error.status != null && error.status != 503) rethrow;
      final record = (await store.cached(kind.name))
          .where((r) => r['id'] == id)
          .firstOrNull;
      if (record == null) rethrow;
      return {...record, '_fromCache': true};
    }
  }
}
