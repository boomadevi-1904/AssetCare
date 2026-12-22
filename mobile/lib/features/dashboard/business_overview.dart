import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';
import '../auth/providers/auth_provider.dart';
import '../synchronization/sync_provider.dart';
import '../inspections/workflow_screens.dart';
import '../inspections/workflow_repository.dart';

class BusinessOverview extends StatefulWidget {
  const BusinessOverview({super.key});
  @override
  State<BusinessOverview> createState() => _BusinessOverviewState();
}

class _BusinessOverviewState extends State<BusinessOverview> {
  Map<String, dynamic>? data;
  String? error;
  bool loading = false, cached = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    final store = context.read<SyncProvider>().store;
    try {
      final result = await context.read<ApiGateway>().request('/api/dashboard');
      await store.cache('dashboard', 'summary', result);
      if (mounted) {
        setState(() {
          data = result;
          cached = false;
        });
      }
    } catch (_) {
      try {
        final stored = await store.cached('dashboard');
        if (mounted && stored.isNotEmpty) {
          setState(() {
            data = stored.first;
            cached = true;
          });
        }
      } catch (_) {
        /* No stored dashboard is a valid first-use state. */
      }
      if (mounted) {
        setState(
          () => error = data == null
              ? 'Business overview unavailable. Connect and retry.'
              : null,
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider>(),
        auth = context.watch<AuthProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          AppMode.demo
              ? 'Demo Mode · stored on this device'
              : auth.offlineMode
              ? 'Offline session · biometrics unlocked'
              : sync.online
              ? 'Backend reachable at last check'
              : 'Backend reachability not confirmed',
        ),
        if (!AppMode.demo && !auth.user!.isAdmin)
          Text(
            'Pending synchronization: ${sync.pending} · Failed: ${sync.failed}',
          ),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (cached) Text('Cached statistics · ${data?['generatedAt']}'),
        if (data != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: (data!['summary'] as Map).entries
                .map(
                  (e) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        '${_label(e.key as String)}\n${e.value}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          for (final key
              in (AppMode.demo
                  ? ['conditions', 'reviews']
                  : ['conditions', 'reviews', 'maintenance']))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _label(key),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    ..._bars(data![key] as Map),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Recent inspections',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if ((data!['recentInspections'] as List).isEmpty)
            const Text('No inspections submitted yet.'),
          for (final item in data!['recentInspections'] as List)
            ListTile(
              title: Text((item['asset'] as Map)['name'] as String),
              subtitle: Text('${item['condition']} · ${item['status']}'),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => RecordDetailScreen(
                    kind: RecordKind.inspections,
                    id: item['id'] as String,
                  ),
                ),
              ),
            ),
        ],
        TextButton(
          onPressed: loading ? null : _load,
          child: const Text('Refresh business overview'),
        ),
      ],
    );
  }

  List<Widget> _bars(Map groups) {
    final total = groups.values.fold<int>(0, (n, v) => n + (v as int));
    if (total == 0) return [const Text('No records yet.')];
    return groups.entries
        .map(
          (e) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${e.key}: ${e.value}'),
                Semantics(
                  label: '${e.key}: ${e.value} of $total',
                  child: LinearProgressIndicator(
                    value: (e.value as int) / total,
                  ),
                ),
              ],
            ),
          ),
        )
        .toList();
  }

  String _label(String value) => value
      .replaceAllMapped(RegExp(r'[A-Z]'), (m) => ' ${m[0]}')
      .replaceFirstMapped(RegExp(r'^.'), (m) => m[0]!.toUpperCase());
}
