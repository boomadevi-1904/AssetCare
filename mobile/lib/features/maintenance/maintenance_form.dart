import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';

class MaintenanceForm extends StatefulWidget {
  const MaintenanceForm({super.key, this.inspection, this.existing});
  final Map<String, dynamic>? inspection, existing;
  @override
  State<MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends State<MaintenanceForm> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(), description = TextEditingController();
  String? assetId, technicianId;
  String priority = 'MEDIUM';
  DateTime? due;
  List<Map<String, dynamic>> assets = [], technicians = [];
  bool busy = true;
  String? error;
  @override
  void initState() {
    super.initState();
    final row = widget.existing ?? widget.inspection;
    assetId = row?['assetId'] as String?;
    technicianId = widget.existing?['assignedTechnicianId'] as String?;
    title.text = widget.existing?['title'] as String? ?? '';
    description.text =
        widget.existing?['description'] as String? ??
        widget.inspection?['remarks'] as String? ??
        '';
    priority = widget.existing?['priority'] as String? ?? 'MEDIUM';
    due = DateTime.tryParse(widget.existing?['dueDate'] as String? ?? '');
    _load();
  }

  Future<List<Map<String, dynamic>>> _pages(
    String path,
    Map<String, dynamic> query,
  ) async {
    final api = context.read<ApiGateway>();
    final rows = <Map<String, dynamic>>[];
    var page = 1;
    while (true) {
      final result = await api.request(
        path,
        query: {...query, 'page': page, 'pageSize': 50},
      );
      rows.addAll(
        (result['data'] as List).map(
          (v) => Map<String, dynamic>.from(v as Map),
        ),
      );
      if ((result['pagination'] as Map)['hasNextPage'] != true) break;
      page++;
      if (!mounted) break;
    }
    return rows;
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final values = await Future.wait([
        _pages('/api/assets', {'status': 'active'}),
        _pages('/api/technicians', {'status': 'active'}),
      ]);
      if (!mounted) return;
      setState(() {
        assets = values[0];
        technicians = values[1]
            .where((t) => t['onboardingStatus'] == 'ACTIVE')
            .toList();
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Connect to load eligible assets and activated technicians.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    if (!form.currentState!.validate() ||
        assetId == null ||
        technicianId == null ||
        busy) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await context.read<ApiGateway>().request(
        widget.existing == null
            ? '/api/maintenance'
            : '/api/maintenance/${widget.existing!['id']}',
        method: widget.existing == null ? 'POST' : 'PATCH',
        body: {
          if (widget.existing == null) 'assetId': assetId,
          if (widget.inspection != null)
            'inspectionId': widget.inspection!['id'],
          'assignedTechnicianId': technicianId,
          'title': title.text.trim(),
          'description': description.text.trim(),
          'priority': priority,
          'dueDate': due?.toUtc().toIso8601String(),
        },
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Maintenance was not saved. Refresh before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.existing == null
            ? 'Create maintenance'
            : 'Edit open maintenance',
      ),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!),
            TextButton(
              onPressed: busy ? null : _load,
              child: const Text('Reload eligible records'),
            ),
          ],
          DropdownButtonFormField<String>(
            key: ValueKey('asset-${assets.length}'),
            initialValue: assets.any((a) => a['id'] == assetId)
                ? assetId
                : null,
            decoration: const InputDecoration(labelText: 'Asset'),
            items: assets
                .map(
                  (a) => DropdownMenuItem(
                    value: a['id'] as String,
                    child: Text('${a['assetCode']} · ${a['name']}'),
                  ),
                )
                .toList(),
            onChanged: widget.existing != null || widget.inspection != null
                ? null
                : (v) => setState(() => assetId = v),
            validator: (v) => v == null ? 'Choose an active asset.' : null,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('tech-${technicians.length}'),
            initialValue: technicians.any((t) => t['id'] == technicianId)
                ? technicianId
                : null,
            decoration: const InputDecoration(labelText: 'Assign technician'),
            items: technicians
                .map(
                  (t) => DropdownMenuItem(
                    value: t['id'] as String,
                    child: Text('${t['name']} · ${t['employeeId'] ?? ''}'),
                  ),
                )
                .toList(),
            onChanged: busy ? null : (v) => setState(() => technicianId = v),
            validator: (v) => v == null ? 'Choose an active technician.' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: title,
            maxLength: 160,
            decoration: const InputDecoration(labelText: 'Title'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter a title.' : null,
          ),
          TextFormField(
            controller: description,
            maxLength: 5000,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Description'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Describe the work.' : null,
          ),
          DropdownButtonFormField<String>(
            initialValue: priority,
            decoration: const InputDecoration(labelText: 'Priority'),
            items: [
              'LOW',
              'MEDIUM',
              'HIGH',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => priority = v!,
          ),
          TextButton(
            onPressed: () async {
              final value = await showDatePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (mounted && value != null) setState(() => due = value);
            },
            child: Text(
              'Due date: ${due?.toLocal().toString().split(' ').first ?? 'Optional'}',
            ),
          ),
          TextButton(
            onPressed: () => setState(() => due = null),
            child: const Text('Clear due date'),
          ),
          FilledButton(
            onPressed: busy ? null : _save,
            child: const Text('Save maintenance'),
          ),
        ],
      ),
    ),
  );
}
