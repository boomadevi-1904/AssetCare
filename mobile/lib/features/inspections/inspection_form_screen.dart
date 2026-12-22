import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:crypto/crypto.dart';

import '../../core/database/local_record.dart';
import '../assets/services/cached_assets_api.dart';
import '../auth/providers/auth_provider.dart';
import '../preparation/preparation_provider.dart';
import '../synchronization/sync_provider.dart';
import 'inspection_validation.dart';

class InspectionFormScreen extends StatefulWidget {
  const InspectionFormScreen({super.key, this.record});
  final LocalInspection? record;
  @override
  State<InspectionFormScreen> createState() => _InspectionFormScreenState();
}

class _InspectionFormScreenState extends State<InspectionFormScreen> {
  late LocalInspection record;
  final remarks = TextEditingController();
  String? condition;
  bool maintenance = false, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final prep = context.read<PreparationProvider>();
    final id = newSubmissionId();
    final existing = widget.record ?? prep.inspection;
    record =
        existing ??
        LocalInspection(
          id: id,
          ownerId: context.read<AuthProvider>().user!.id,
          payload: {
            'clientSubmissionId': id,
            'assetId': prep.asset?.id,
            'inspectedAt': DateTime.now().toUtc().toIso8601String(),
          },
          assetSnapshot: prep.asset == null ? null : assetJson(prep.asset!),
        );
    if (widget.record == null) prep.inspection = record;
    remarks.text = record.payload['remarks'] as String? ?? '';
    condition = record.payload['condition'] as String?;
    maintenance = record.payload['maintenanceRequired'] == true;
    if (existing == null) {
      _location();
      if (prep.photoPath != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _importPhoto());
      }
    }
  }

  void _location() {
    final p = context.read<PreparationProvider>().position;
    if (p != null) {
      record.payload.addAll({
        'latitude': p.latitude,
        'longitude': p.longitude,
        'locationAccuracy': p.accuracy,
        'locationCapturedAt': p.timestamp.toUtc().toIso8601String(),
      });
    }
  }

  Future<void> _work(Future<void> Function() action) async {
    if (busy || !record.editable) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not save or capture evidence. Check permissions and available private storage.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _importPhoto() => _work(() async {
    if (record.photos.length >= 3) return;
    final prep = context.read<PreparationProvider>();
    if (prep.photoPath == null) return;
    final bytes = await prep.readPhoto();
    if (!mounted) return;
    final checksum = sha256.convert(bytes).toString();
    if (record.photoChecksums.contains(checksum)) {
      error = 'This photo is already attached. Capture a new photo if needed.';
      return;
    }
    final name = await context.read<SyncProvider>().files.save(
      record.id,
      bytes,
    );
    record.photoChecksums = [...record.photoChecksums, checksum];
    record.photos = [...record.photos, name];
    if (!mounted) return;
    _update();
    await context.read<SyncProvider>().save(record, queue: false);
  });
  void _update() {
    record.payload.addAll({
      'condition': condition,
      'remarks': remarks.text.trim(),
      'maintenanceRequired': maintenance,
    });
  }

  Future<void> _save() => _work(() async {
    _update();
    await context.read<SyncProvider>().save(record, queue: false);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved as draft.')));
    }
  });
  Future<void> _review() async {
    _update();
    final errors = validateInspection(
      record.payload,
      record.photos.length,
      allowUnavailableLocation: AppMode.demo,
    );
    if (errors.isNotEmpty) {
      setState(() => error = errors.join('\n'));
      return;
    }
    await _save();
    if (!mounted || error != null) return;
    final submitted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => InspectionReviewScreen(record: record)),
    );
    if (submitted == true && mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _update();
    remarks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prep = context.watch<PreparationProvider>();
    final sync = context.watch<SyncProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Inspection form')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            record.assetSnapshot?['name'] as String? ??
                'Select an asset before inspecting',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            '${record.assetSnapshot?['assetCode'] ?? ''} · ${record.assetSnapshot?['category'] ?? ''}\n${record.assetSnapshot?['location'] ?? ''}',
          ),
          if (record.assetSnapshot?['description'] != null)
            Text(record.assetSnapshot!['description'] as String),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: condition,
            decoration: const InputDecoration(labelText: 'Condition'),
            items: [
              'GOOD',
              'FAIR',
              'DAMAGED',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: busy ? null : (v) => setState(() => condition = v),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: remarks,
            maxLength: 5000,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Remarks',
              helperText: 'Maintenance requests need at least 10 characters.',
            ),
          ),
          SwitchListTile(
            title: const Text('Maintenance required'),
            value: maintenance,
            onChanged: busy ? null : (v) => setState(() => maintenance = v),
          ),
          for (final name in record.photos)
            Card(
              child: Column(
                children: [
                  FutureBuilder(
                    future: sync.files.read(record.id, name),
                    builder: (context, snapshot) => snapshot.hasData
                        ? Image.memory(
                            snapshot.data!,
                            height: 180,
                            semanticLabel: 'Captured inspection evidence',
                          )
                        : Text(
                            snapshot.hasError
                                ? 'Evidence file unavailable'
                                : 'Loading photo…',
                          ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => _work(() async {
                            final index = record.photos.indexOf(name);
                            await sync.files.remove(record.id, [name]);
                            record.photos = [...record.photos]..removeAt(index);
                            if (record.photoChecksums.length > index) {
                              record.photoChecksums = [...record.photoChecksums]
                                ..removeAt(index);
                            }
                            _update();
                            await sync.save(record, queue: false);
                          }),
                    child: const Text('Remove photo'),
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed:
                busy ||
                    prep.busy ||
                    !record.editable ||
                    record.photos.length >= 3
                ? null
                : () async {
                    await _save();
                    if (!mounted || error != null) return;
                    await prep.removePhoto();
                    await prep.capturePhoto();
                    if (mounted && prep.photoPath != null) await _importPhoto();
                  },
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text('Capture evidence (${record.photos.length}/3)'),
          ),
          if (prep.photoPath != null && record.photos.length < 3)
            TextButton(
              onPressed: busy || !record.editable ? null : _importPhoto,
              child: const Text('Use prepared / recovered photo'),
            ),
          if (AppMode.demo && record.payload['latitude'] == null)
            const Text(
              'GPS unavailable / not captured. You may submit this demo inspection without a location.',
            ),
          Text(
            'GPS: ${record.payload['latitude'] ?? 'Not captured'}, ${record.payload['longitude'] ?? 'Not captured'}\nAccuracy: ${record.payload['locationAccuracy'] ?? '—'} m\nCaptured: ${record.payload['locationCapturedAt'] ?? '—'}',
          ),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    await prep.captureLocation();
                    if (mounted) setState(_location);
                  },
            child: const Text('Capture / retry GPS'),
          ),
          if (prep.error != null) Text(prep.error!),
          Text('Inspection time: ${record.payload['inspectedAt']}'),
          if (!sync.store.persistent)
            const Text(
              'Chrome is an online development client. Persistent offline evidence requires Android.',
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (busy || prep.busy) const LinearProgressIndicator(),
          OutlinedButton(
            onPressed: busy ? null : _save,
            child: const Text('Save incomplete draft'),
          ),
          FilledButton(
            onPressed: busy || prep.busy ? null : _review,
            child: const Text('Review inspection'),
          ),
        ],
      ),
    );
  }
}

class InspectionReviewScreen extends StatefulWidget {
  const InspectionReviewScreen({super.key, required this.record});
  final LocalInspection record;
  @override
  State<InspectionReviewScreen> createState() => _InspectionReviewScreenState();
}

class _InspectionReviewScreenState extends State<InspectionReviewScreen> {
  bool busy = false;
  String? message;
  Future<void> _submit(bool online) async {
    if (busy) return;
    setState(() => busy = true);
    final sync = context.read<SyncProvider>();
    try {
      await sync.save(widget.record, queue: true, synchronize: false);
      if (online && !AppMode.demo) await sync.sync();
      final saved = (await sync.store.records()).firstWhere(
        (r) => r.id == widget.record.id,
      );
      if (!mounted) return;
      // Persistent evidence is in a separate tree. Retire this transient capture
      // so reopening preparation cannot accidentally create a second logical form.
      final preparation = context.read<PreparationProvider>();
      if (preparation.inspection?.id == widget.record.id) {
        await preparation.discard();
      }
      final resultMessage = saved.state == SyncState.synced
          ? 'Submitted successfully.'
          : saved.state == SyncState.actionRequired
          ? AppMode.demo
                ? 'Saved locally. ${saved.error ?? 'Submission requires attention.'}'
                : 'Saved offline. Synchronization requires attention.'
          : 'Saved offline. Waiting for synchronization.';
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(resultMessage)));
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Could not safely queue this inspection. Evidence is retained.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider>(), r = widget.record;
    final user = context.watch<AuthProvider>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Review inspection')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '${r.assetSnapshot?['name']} · ${r.assetSnapshot?['assetCode']}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            'Technician: ${user.name}\nEmployee: ${user.employeeId ?? '—'}\nCondition: ${r.payload['condition']}\nMaintenance: ${r.payload['maintenanceRequired'] == true ? 'Yes' : 'No'}\nRemarks: ${r.payload['remarks']}',
          ),
          Text(
            'GPS: ${r.payload['latitude'] ?? 'Unavailable'}, ${r.payload['longitude'] ?? 'Unavailable'}\nAccuracy: ${r.payload['locationAccuracy']} m\nLocation captured: ${r.payload['locationCapturedAt']}\nInspected: ${r.payload['inspectedAt']}',
          ),
          Text(
            AppMode.demo
                ? 'Stored locally on this device'
                : sync.online
                ? 'Backend reachable at last check'
                : 'Offline or backend not yet verified',
          ),
          for (final name in r.photos)
            FutureBuilder(
              future: sync.files.read(r.id, name),
              builder: (context, snapshot) => snapshot.hasData
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Image.memory(snapshot.data!, height: 220),
                    )
                  : const Text('Photo unavailable'),
            ),
          Text(
            AppMode.demo
                ? 'Submission and admin review are saved locally. Photos remain in application-private storage.'
                : 'Submission keeps one identifier across retries. Server review is separate from device synchronization.',
          ),
          if (message != null) Text(message!),
          if (busy) const LinearProgressIndicator(),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Edit Inspection'),
          ),
          if (!AppMode.demo)
            OutlinedButton(
              onPressed: busy ? null : () => _submit(false),
              child: const Text('Save Offline'),
            ),
          FilledButton(
            onPressed: busy ? null : () => _submit(true),
            child: const Text('Submit Inspection'),
          ),
        ],
      ),
    );
  }
}
