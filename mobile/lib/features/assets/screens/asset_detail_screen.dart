import '../../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_gateway.dart';
import '../models/asset.dart';
import '../providers/assets_provider.dart';
import '../widgets/asset_qr.dart';
import '../../preparation/preparation_provider.dart';
import '../../preparation/preparation_screen.dart';
import 'asset_form_screen.dart';
import '../../inspections/workflow_screens.dart';
import '../../inspections/workflow_repository.dart';

class AssetDetailScreen extends StatefulWidget {
  const AssetDetailScreen({super.key, required this.id});
  final String id;
  @override
  State<AssetDetailScreen> createState() => _AssetDetailScreenState();
}

class _AssetDetailScreenState extends State<AssetDetailScreen> {
  late Future<Asset> _asset;
  bool _changing = false;
  @override
  void initState() {
    super.initState();
    _asset = context.read<AssetsProvider>().api.detail(widget.id);
  }

  void _reload() {
    final request = context.read<AssetsProvider>().api.detail(widget.id);
    setState(() {
      _asset = request;
    });
  }

  Future<void> _edit(Asset asset) async {
    final result = await Navigator.of(context).push<Asset>(
      MaterialPageRoute(builder: (_) => AssetFormScreen(asset: asset)),
    );
    if (mounted && result != null) {
      setState(() {
        _asset = Future.value(result);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Asset updated.')));
    }
  }

  Future<void> _change(Asset asset) async {
    if (asset.isActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Deactivate asset?'),
          content: const Text(
            'The asset will be hidden from technicians. Its inspection history and QR code are preserved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _changing = true);
    try {
      final changed = await context.read<AssetsProvider>().changeActive(asset);
      if (mounted) {
        setState(() {
          _asset = Future.value(changed);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              changed.isActive ? 'Asset reactivated.' : 'Asset deactivated.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiFailure ? error.message : 'Could not update asset.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AssetsProvider>().isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asset details'),
        actions: [
          IconButton(
            tooltip: 'Refresh details',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<Asset>(
        future: _asset,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Asset details are unavailable. It may be inactive or your connection may be interrupted.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _reload,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          final asset = snapshot.requireData;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      asset.assetCode,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      asset.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    Text('Category: ${asset.category}'),
                    if (asset.cachedAt != null)
                      Text(
                        'Cached asset · ${asset.cachedAt!.toLocal()}. The server rechecks availability on submission.',
                      ),
                    const SizedBox(height: 8),
                    Text('Location: ${asset.location}'),
                    const SizedBox(height: 8),
                    Text(
                      asset.isActive ? 'Active' : 'Inactive',
                      style: TextStyle(
                        color: asset.isActive
                            ? const Color(0xFF166534)
                            : const Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      asset.description?.isNotEmpty == true
                          ? asset.description!
                          : 'No description provided.',
                    ),
                    const SizedBox(height: 24),
                    if (!admin && asset.isActive)
                      FilledButton(
                        onPressed: () async {
                          final draft = context.read<PreparationProvider>();
                          if (draft.hasDraft &&
                              draft.asset != null &&
                              draft.asset!.id != asset.id) {
                            final replace = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text(
                                  'Replace current preparation?',
                                ),
                                content: const Text(
                                  'Your previous private draft will be discarded.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Replace'),
                                  ),
                                ],
                              ),
                            );
                            if (replace != true) return;
                            await draft.discard();
                          }
                          if (!context.mounted) return;
                          draft.select(asset);
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PreparationScreen(),
                            ),
                          );
                        },
                        child: const Text('Start Inspection Preparation'),
                      ),
                    Center(child: AssetQr(assetCode: asset.assetCode)),
                    if (admin) ...[
                      TextButton(
                        onPressed: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RecordsScreen(
                              kind: RecordKind.inspections,
                              assetId: asset.id,
                            ),
                          ),
                        ),
                        child: const Text('View asset inspections'),
                      ),
                      if (!AppMode.demo)
                        TextButton(
                          onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RecordsScreen(
                                kind: RecordKind.maintenance,
                                assetId: asset.id,
                              ),
                            ),
                          ),
                          child: const Text('View asset maintenance'),
                        ),
                    ],
                    const SizedBox(height: 8),
                    SelectableText(
                      assetQrPayload(asset.assetCode),
                      textAlign: TextAlign.center,
                    ),
                    if (admin) ...[
                      TextButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (context) => Dialog(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(asset.assetCode),
                                  const SizedBox(height: 12),
                                  LayoutBuilder(
                                    builder: (context, constraints) => AssetQr(
                                      assetCode: asset.assetCode,
                                      size: (constraints.maxWidth - 24).clamp(
                                        100.0,
                                        360.0,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.zoom_in),
                        label: const Text('Larger QR preview'),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _changing ? null : () => _edit(asset),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit Asset'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _changing ? null : () => _change(asset),
                        child: Text(
                          _changing
                              ? 'Updating…'
                              : asset.isActive
                              ? 'Deactivate Asset'
                              : 'Reactivate Asset',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
