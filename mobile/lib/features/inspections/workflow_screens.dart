import '../../core/config/app_mode.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';
import '../auth/providers/auth_provider.dart';
import '../synchronization/sync_provider.dart';
import '../synchronization/sync_screen.dart';
import '../maintenance/maintenance_form.dart';
import 'workflow_repository.dart';

String recordTitle(RecordKind kind, Map<String, dynamic> row) {
  if (kind == RecordKind.inspections) {
    return (row['asset'] as Map?)?['name'] as String? ?? 'Inspection';
  }
  return row['title'] as String? ?? 'Maintenance';
}

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key, required this.kind, this.assetId});
  final RecordKind kind;
  final String? assetId;
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  final search = TextEditingController();
  String status = '', condition = '', maintenance = '';
  Map<String, dynamic> advanced = {};
  List<Map<String, dynamic>> rows = [];
  bool loading = true, hasMore = false, cached = false;
  String? error;
  int page = 1, generation = 0;
  WorkflowRepository get repository => WorkflowRepository(
    context.read<ApiGateway>(),
    context.read<SyncProvider>().store,
  );
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final operation = ++generation;
    final next = more ? page + 1 : 1;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final query = <String, dynamic>{
        'page': next,
        'pageSize': 20,
        ...advanced,
        if (widget.assetId != null) 'assetId': widget.assetId,
        if (status.isNotEmpty) 'status': status,
        if (widget.kind == RecordKind.inspections &&
            search.text.trim().isNotEmpty)
          'search': search.text.trim(),
        if (condition.isNotEmpty) 'condition': condition,
        if (maintenance.isNotEmpty) 'maintenanceRequired': maintenance,
      };
      final result = await repository.list(widget.kind, query);
      if (!mounted || operation != generation) return;
      setState(() {
        rows = more ? [...rows, ...result.rows] : result.rows;
        hasMore = result.hasMore;
        cached = result.cached;
        page = next;
      });
    } catch (e) {
      if (mounted && operation == generation) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Could not load records. Retry.',
        );
      }
    } finally {
      if (mounted && operation == generation) setState(() => loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final api = context.read<ApiGateway>();
    if (widget.kind == RecordKind.notifications) {
      try {
        await api.request(
          '/api/notifications/${row['id']}/read',
          method: 'PATCH',
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Read state was not confirmed. Retry when online.'),
            ),
          );
        }
      }
      if (!mounted) return;
      final kind = row['inspectionId'] != null
          ? RecordKind.inspections
          : row['maintenanceId'] != null
          ? RecordKind.maintenance
          : null;
      if (kind != null) {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => RecordDetailScreen(
              kind: kind,
              id: (row['inspectionId'] ?? row['maintenanceId']) as String,
            ),
          ),
        );
      }
    } else {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              RecordDetailScreen(kind: widget.kind, id: row['id'] as String),
        ),
      );
    }
    if (mounted) await _load();
  }

  Future<void> _advanced() async {
    final value = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _InspectionFilters(
        initial: advanced,
        admin: context.read<AuthProvider>().user!.isAdmin,
      ),
    );
    if (value != null && mounted) {
      advanced = value;
      await _load();
    }
  }

  @override
  void dispose() {
    generation++;
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AuthProvider>().user!.isAdmin;
    final title = switch (widget.kind) {
      RecordKind.inspections =>
        admin ? 'Inspection review' : 'Inspection history',
      RecordKind.maintenance => 'Maintenance',
      RecordKind.notifications => 'Notifications',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Refresh records',
            onPressed: loading ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (cached)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Cached information · connect to refresh.'),
                ),
              ),
            if (widget.kind == RecordKind.inspections) ...[
              TextField(
                controller: search,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Search asset or technician',
                ),
                onSubmitted: (_) => _load(),
              ),
              DropdownButtonFormField<String>(
                initialValue: '',
                decoration: const InputDecoration(labelText: 'Review status'),
                items: ['', 'PENDING', 'APPROVED', 'REJECTED']
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.isEmpty ? 'All' : s),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  status = v!;
                  _load();
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: '',
                decoration: const InputDecoration(labelText: 'Condition'),
                items: ['', 'GOOD', 'FAIR', 'DAMAGED']
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.isEmpty ? 'All' : s),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  condition = v!;
                  _load();
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: '',
                decoration: const InputDecoration(
                  labelText: 'Maintenance required',
                ),
                items: ['', 'true', 'false']
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(
                          s.isEmpty
                              ? 'All'
                              : s == 'true'
                              ? 'Yes'
                              : 'No',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  maintenance = v!;
                  _load();
                },
              ),
              TextButton(
                onPressed: _advanced,
                child: const Text('Technician, asset and date filters'),
              ),
              if (!admin)
                TextButton.icon(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => const SyncScreen()),
                  ),
                  icon: const Icon(Icons.sync),
                  label: Text(
                    AppMode.demo
                        ? 'Local drafts'
                        : 'Waiting / failed synchronization',
                  ),
                ),
            ],
            if (widget.kind == RecordKind.maintenance)
              DropdownButtonFormField<String>(
                initialValue: '',
                items: ['', 'OPEN', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED']
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(s.isEmpty ? 'All statuses' : s),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  status = v!;
                  _load();
                },
              ),
            if (widget.kind == RecordKind.notifications)
              TextButton(
                onPressed: () async {
                  try {
                    await context.read<ApiGateway>().request(
                      '/api/notifications/read-all',
                      method: 'POST',
                    );
                    await _load();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not mark notifications as read.',
                          ),
                        ),
                      );
                    }
                  }
                },
                child: const Text('Mark all as read'),
              ),
            if (loading) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(error!),
              TextButton(onPressed: () => _load(), child: const Text('Retry')),
            ],
            if (!loading && rows.isEmpty && error == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No records match these filters.'),
              ),
            for (final row in rows)
              Card(
                child: ListTile(
                  leading: Icon(
                    widget.kind == RecordKind.notifications
                        ? row['isRead'] == true
                              ? Icons.notifications_none
                              : Icons.notifications_active
                        : widget.kind == RecordKind.inspections
                        ? Icons.fact_check_outlined
                        : Icons.build_outlined,
                  ),
                  title: Text(recordTitle(widget.kind, row)),
                  subtitle: Text(
                    widget.kind == RecordKind.notifications
                        ? '${row['message']}\n${row['createdAt']}'
                        : '${row['status']} · ${row['condition'] ?? row['priority']}\n${row['inspectedAt'] ?? row['createdAt']}',
                  ),
                  isThreeLine: true,
                  onTap: () => _open(row),
                ),
              ),
            if (hasMore)
              OutlinedButton(
                onPressed: loading ? null : () => _load(more: true),
                child: const Text('Load more'),
              ),
          ],
        ),
      ),
      floatingActionButton: admin && widget.kind == RecordKind.maintenance
          ? FloatingActionButton(
              tooltip: 'Create maintenance',
              onPressed: () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const MaintenanceForm()),
                );
                if (mounted) await _load();
              },
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}

class RecordDetailScreen extends StatefulWidget {
  const RecordDetailScreen({super.key, required this.kind, required this.id});
  final RecordKind kind;
  final String id;
  @override
  State<RecordDetailScreen> createState() => _RecordDetailScreenState();
}

class _RecordDetailScreenState extends State<RecordDetailScreen> {
  Map<String, dynamic>? row;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await WorkflowRepository(
        context.read<ApiGateway>(),
        context.read<SyncProvider>().store,
      ).detail(widget.kind, widget.id);
      if (mounted) setState(() => row = result);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure ? e.message : 'Could not load details.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _action(String action, {bool remarksRequired = false}) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) =>
          _RemarksDialog(action: action, requiredRemarks: remarksRequired),
    );
    if (value == null || !mounted || busy) return;
    setState(() => busy = true);
    try {
      await context.read<ApiGateway>().request(
        '/api/${widget.kind.name}/${widget.id}/$action',
        method: 'POST',
        body: widget.kind == RecordKind.inspections
            ? {'reviewRemarks': value}
            : action == 'start'
            ? {}
            : {'remarks': value},
      );
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Action was not confirmed. Refresh before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AuthProvider>().user!.isAdmin, r = row;
    final canChange = !busy && r?['_fromCache'] != true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Record details'),
        actions: [
          IconButton(
            tooltip: 'Refresh details',
            onPressed: busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!),
            TextButton(
              onPressed: busy ? null : _load,
              child: const Text('Retry details'),
            ),
          ],
          if (r != null) ...[
            if (r['_fromCache'] == true)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Cached details · Connect to refresh evidence and make changes.',
                  ),
                ),
              ),
            Text(
              recordTitle(widget.kind, r),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              'Asset: ${(r['asset'] as Map?)?['assetCode']}\nLocation: ${(r['asset'] as Map?)?['location']}\nStatus: ${r['status']}',
            ),
            if (widget.kind == RecordKind.inspections) ...[
              Text(
                'Technician: ${(r['technician'] as Map?)?['name']}\nCondition: ${r['condition']}\nMaintenance required: ${r['maintenanceRequired']}\nRemarks: ${r['remarks']}\nGPS: ${r['latitude'] ?? 'Unavailable'}, ${r['longitude'] ?? 'Unavailable'}\nAccuracy: ${r['locationAccuracy'] ?? 'Legacy record: unavailable'} m\nLocation captured: ${r['locationCapturedAt'] ?? 'Unavailable'}\nInspected: ${r['inspectedAt']}\nSubmitted: ${r['submittedAt']}\nReviewer: ${(r['reviewer'] as Map?)?['name'] ?? 'Pending'}\nReview remarks: ${r['reviewRemarks'] ?? '—'}\nReviewed: ${r['reviewedAt'] ?? '—'}',
              ),
              if (r['_fromCache'] == true)
                const Text(
                  'Private server photos require a connection. Retained local evidence is available in Synchronization Center.',
                )
              else
                for (final a in r['attachments'] as List? ?? [])
                  AuthorizedPhoto(
                    path:
                        '/api/inspections/${r['id']}/attachments/${(a as Map)['id']}',
                  ),
              if (admin && r['status'] == 'PENDING') ...[
                FilledButton(
                  onPressed: !canChange ? null : () => _action('approve'),
                  child: const Text('Approve inspection'),
                ),
                OutlinedButton(
                  onPressed: !canChange
                      ? null
                      : () => _action('reject', remarksRequired: true),
                  child: const Text('Reject inspection'),
                ),
              ],
              if (!AppMode.demo && admin && r['maintenanceRequired'] == true)
                OutlinedButton(
                  onPressed: !canChange
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MaintenanceForm(inspection: r),
                          ),
                        ),
                  child: const Text('Create maintenance request'),
                ),
            ] else ...[
              Text(
                'Priority: ${r['priority']}\nAssigned: ${(r['assignedTechnician'] as Map?)?['name']}\nDescription: ${r['description']}\nDue: ${r['dueDate'] ?? 'Not set'}\nResolution: ${r['resolutionRemarks'] ?? '—'}\nCompleted: ${r['completedAt'] ?? '—'}\nCancellation: ${r['cancellationReason'] ?? '—'}',
              ),
              if (!admin && r['status'] == 'OPEN')
                FilledButton(
                  onPressed: !canChange ? null : () => _action('start'),
                  child: const Text('Start work'),
                ),
              if (!admin && r['status'] == 'IN_PROGRESS')
                FilledButton(
                  onPressed: !canChange
                      ? null
                      : () => _action('complete', remarksRequired: true),
                  child: const Text('Complete work'),
                ),
              if (admin && r['status'] == 'OPEN')
                OutlinedButton(
                  onPressed: !canChange
                      ? null
                      : () async {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MaintenanceForm(existing: r),
                            ),
                          );
                          if (mounted) await _load();
                        },
                  child: const Text('Edit / reassign open work'),
                ),
              if (admin && ['OPEN', 'IN_PROGRESS'].contains(r['status']))
                OutlinedButton(
                  onPressed: !canChange
                      ? null
                      : () => _action('cancel', remarksRequired: true),
                  child: const Text('Cancel maintenance'),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class AuthorizedPhoto extends StatefulWidget {
  const AuthorizedPhoto({super.key, required this.path});
  final String path;
  @override
  State<AuthorizedPhoto> createState() => _AuthorizedPhotoState();
}

class _AuthorizedPhotoState extends State<AuthorizedPhoto> {
  late Future<Uint8List> bytes;
  Future<Uint8List> _read() =>
      context.read<ApiGateway>().readPhoto(widget.path);

  @override
  void initState() {
    super.initState();
    bytes = _read();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: bytes,
    builder: (context, snapshot) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: snapshot.hasData
          ? Semantics(
              label: 'Private inspection evidence',
              child: InteractiveViewer(
                child: Image.memory(snapshot.data!, height: 260),
              ),
            )
          : snapshot.hasError
          ? TextButton(
              onPressed: () => setState(() => bytes = _read()),
              child: const Text('Retry private photo'),
            )
          : const LinearProgressIndicator(),
    ),
  );
}

class _RemarksDialog extends StatefulWidget {
  const _RemarksDialog({required this.action, required this.requiredRemarks});
  final String action;
  final bool requiredRemarks;
  @override
  State<_RemarksDialog> createState() => _RemarksDialogState();
}

class _RemarksDialogState extends State<_RemarksDialog> {
  final remarks = TextEditingController();
  @override
  void dispose() {
    remarks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Confirm ${widget.action}?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppMode.demo
                ? 'Your local account and review decision will be saved on this device.'
                : 'The server records your identity and validates the current state.',
          ),
          TextField(
            controller: remarks,
            maxLength: 5000,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: widget.requiredRemarks
                  ? 'Remarks (10+ characters)'
                  : 'Remarks (optional)',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: widget.requiredRemarks && remarks.text.trim().length < 10
            ? null
            : () => Navigator.pop(context, remarks.text.trim()),
        child: const Text('Confirm'),
      ),
    ],
  );
}

class _InspectionFilters extends StatefulWidget {
  const _InspectionFilters({required this.initial, required this.admin});
  final Map<String, dynamic> initial;
  final bool admin;
  @override
  State<_InspectionFilters> createState() => _InspectionFiltersState();
}

class _InspectionFiltersState extends State<_InspectionFilters> {
  late final tech = TextEditingController(
    text: widget.initial['technicianId'] as String? ?? '',
  );
  late final asset = TextEditingController(
    text: widget.initial['assetId'] as String? ?? '',
  );
  late DateTime? from = DateTime.tryParse(
    widget.initial['from'] as String? ?? '',
  );
  late DateTime? to = DateTime.tryParse(widget.initial['to'] as String? ?? '');
  @override
  void dispose() {
    tech.dispose();
    asset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Inspection filters'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.admin)
            TextField(
              controller: tech,
              decoration: const InputDecoration(
                labelText: 'Technician UUID (optional)',
              ),
            ),
          TextField(
            controller: asset,
            decoration: const InputDecoration(
              labelText: 'Asset UUID (optional)',
            ),
          ),
          TextButton(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (d != null && mounted) setState(() => from = d);
            },
            child: Text(
              'From: ${from?.toLocal().toString().split(' ').first ?? 'Any'}',
            ),
          ),
          TextButton(
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (d != null && mounted) {
                setState(
                  () => to = d
                      .add(const Duration(days: 1))
                      .subtract(const Duration(milliseconds: 1)),
                );
              }
            },
            child: Text(
              'To: ${to?.toLocal().toString().split(' ').first ?? 'Any'}',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{}),
        child: const Text('Clear'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{
          if (widget.admin && tech.text.trim().isNotEmpty)
            'technicianId': tech.text.trim(),
          if (asset.text.trim().isNotEmpty) 'assetId': asset.text.trim(),
          if (from != null) 'from': from!.toUtc().toIso8601String(),
          if (to != null) 'to': to!.toUtc().toIso8601String(),
        }),
        child: const Text('Apply'),
      ),
    ],
  );
}
