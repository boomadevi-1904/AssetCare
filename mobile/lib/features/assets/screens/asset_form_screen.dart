import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/config/input_validation.dart';
import '../../../core/network/api_gateway.dart';
import '../models/asset.dart';
import '../providers/assets_provider.dart';

class AssetFormScreen extends StatefulWidget {
  const AssetFormScreen({super.key, this.asset});
  final Asset? asset;
  @override
  State<AssetFormScreen> createState() => _AssetFormScreenState();
}

class _AssetFormScreenState extends State<AssetFormScreen> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final a = widget.asset;
    _fields = {
      for (final entry in {
        'assetCode': a?.assetCode ?? '',
        'name': a?.name ?? '',
        'category': a?.category ?? '',
        'location': a?.location ?? '',
        'description': a?.description ?? '',
      }.entries)
        entry.key: TextEditingController(text: entry.value),
    };
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = {
      for (final entry in _fields.entries) entry.key: entry.value.text.trim(),
    };
    if (widget.asset != null) {
      body.remove('assetCode');
    } else {
      body['assetCode'] = body['assetCode']!.toUpperCase();
    }
    try {
      final asset = await context.read<AssetsProvider>().save(
        body,
        id: widget.asset?.id,
      );
      if (mounted) Navigator.of(context).pop(asset);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is ApiFailure
              ? error.message
              : 'Could not save asset. Please retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.read<AssetsProvider>().isAdmin) {
      return const Scaffold(
        body: Center(child: Text('Administrator permission required.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.asset == null ? 'Add Asset' : 'Edit Asset'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in [
                    'assetCode',
                    'name',
                    'category',
                    'location',
                    'description',
                  ]) ...[
                    TextFormField(
                      key: Key('asset-$field'),
                      controller: _fields[field],
                      enabled:
                          !_saving &&
                          !(field == 'assetCode' && widget.asset != null),
                      maxLines: field == 'description' ? 4 : 1,
                      decoration: InputDecoration(
                        labelText: switch (field) {
                          'assetCode' => 'Asset code',
                          'name' => 'Name',
                          'category' => 'Category',
                          'location' => 'Location',
                          _ => 'Description (optional)',
                        },
                        helperText: field == 'assetCode'
                            ? 'Permanent code for printed QR labels.'
                            : null,
                      ),
                      validator: (value) {
                        if (field == 'description') {
                          return (value?.length ?? 0) > 5000
                              ? 'Description is too long.'
                              : null;
                        }
                        final max = switch (field) {
                          'assetCode' => 64,
                          'name' => 160,
                          'category' => 100,
                          _ => 255,
                        };
                        final required = requiredText(
                          value,
                          field == 'assetCode' ? 'Asset code' : field,
                          max,
                        );
                        if (required != null) return required;
                        if (field == 'assetCode' &&
                            !RegExp(r'^[A-Z0-9][A-Z0-9_-]*$')
                                .hasMatch(value!.trim().toUpperCase())) {
                          return 'Use letters, numbers, hyphens or underscores.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save Asset'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
