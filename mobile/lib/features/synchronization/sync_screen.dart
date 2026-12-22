import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/database/local_record.dart';
import '../inspections/inspection_form_screen.dart';
import 'sync_provider.dart';

String syncLabel(SyncState state) => switch (state) {
  SyncState.draft => 'Saved as draft',
  SyncState.queued => 'Waiting for synchronization',
  SyncState.syncing => 'Synchronizing',
  SyncState.synced => 'Submitted successfully',
  SyncState.retryableFailure => 'Waiting for retry',
  SyncState.actionRequired => 'Synchronization requires attention',
};

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  String filter = 'all';
  Future<void> _discard(LocalInspection record) async {
    final sync = context.read<SyncProvider>();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard local inspection?'),
        content: Text(
          AppMode.demo
              ? 'This removes this incomplete draft and its private photos. Submitted inspections are preserved.'
              : 'This deletes this local record and its private photos. Unsynchronized work cannot be recovered. Server-confirmed inspections remain on the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep work'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await sync.discard(record);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Reconcile before discarding. Private evidence is retained.',
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider>();
    final rows = sync.records.where(
      (r) =>
          filter == 'all' ||
          (filter == 'drafts' && r.state == SyncState.draft) ||
          (filter == 'waiting' &&
              [SyncState.queued, SyncState.syncing].contains(r.state)) ||
          (filter == 'failed' &&
              [
                SyncState.retryableFailure,
                SyncState.actionRequired,
              ].contains(r.state)),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppMode.demo
              ? 'Local drafts and submissions'
              : 'Synchronization center',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            AppMode.demo
                ? 'Demo records remain on this device'
                : sync.online
                ? 'Backend reachable at last check'
                : 'Offline or backend unavailable',
          ),
          if (!AppMode.demo)
            Text(
              'Pending: ${sync.pending} · Failed: ${sync.failed}\nLast successful sync: ${sync.lastSuccess?.toLocal() ?? 'Never'}',
            ),
          if (!sync.store.persistent)
            const Text(
              'Chrome data is memory-only. Use Android for persistent offline work.',
            ),
          Text(
            AppMode.demo
                ? 'Local drafts and submitted evidence survive logout. Submitted demo photos are retained for admin review.'
                : 'Logout and revocation retain queued work privately for its owner. Sign in as the same owner to recover it. Uncertain submissions must be reconciled before deletion.',
          ),
          if (!AppMode.demo)
            SwitchListTile(
              title: const Text('Automatic foreground synchronization'),
              value: sync.autoSync,
              onChanged: sync.running ? null : sync.setAutoSync,
            ),
          FilledButton.icon(
            onPressed: sync.running ? null : sync.sync,
            icon: const Icon(Icons.sync),
            label: Text(AppMode.demo ? 'Retry local submissions' : 'Sync Now'),
          ),
          if (sync.running) const LinearProgressIndicator(),
          if (sync.message != null) Text(sync.message!),
          DropdownButtonFormField<String>(
            initialValue: 'all',
            items: [
              'all',
              'drafts',
              'waiting',
              'failed',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => setState(() => filter = v!),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No local inspections in this view.'),
            ),
          for (final r in rows)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.assetSnapshot?['name'] as String? ?? 'Inspection draft',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${AppMode.demo && r.state == SyncState.actionRequired
                          ? 'Local submission requires attention'
                          : AppMode.demo && r.state == SyncState.queued
                          ? 'Waiting for local submission'
                          : syncLabel(r.state)}\n${r.updatedAt.toLocal()}\nPhotos: ${r.photos.length} · Attempts: ${r.attempts}',
                    ),
                    if (r.error != null) Text(r.error!),
                    Text(
                      'Condition: ${r.payload['condition'] ?? 'Incomplete'}\nRemarks: ${r.payload['remarks'] ?? ''}',
                    ),
                    if (r.uncertain)
                      const Text(
                        'Server persistence is uncertain. Editing and deletion are locked.',
                      ),
                    for (final name in r.photos)
                      FutureBuilder(
                        future: sync.files.read(r.id, name),
                        builder: (context, snapshot) => snapshot.hasData
                            ? Image.memory(snapshot.data!, height: 140)
                            : const Text('Private photo unavailable'),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (r.editable)
                          TextButton(
                            onPressed: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InspectionFormScreen(
                                  record: LocalInspection.fromJson(r.toJson()),
                                ),
                              ),
                            ),
                            child: const Text('Continue draft'),
                          ),
                        if (![
                          SyncState.draft,
                          SyncState.synced,
                        ].contains(r.state))
                          TextButton(
                            onPressed: sync.running
                                ? null
                                : () => sync.retry(r),
                            child: const Text('Retry / reconcile'),
                          ),
                        if (!r.uncertain &&
                            r.state != SyncState.syncing &&
                            (!AppMode.demo || r.state != SyncState.synced))
                          TextButton(
                            onPressed: sync.running ? null : () => _discard(r),
                            child: const Text('Discard local copy'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
