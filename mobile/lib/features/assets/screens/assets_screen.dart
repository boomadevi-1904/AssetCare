import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/assets_provider.dart';
import 'asset_detail_screen.dart';
import '../services/cached_assets_api.dart';

class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key});
  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  late final TextEditingController _search;
  Timer? _debounce;
  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: context.read<AssetsProvider>().search,
    );
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assets = context.watch<AssetsProvider>();
    final categories = {
      '',
      ...assets.categories,
      if (assets.category.isNotEmpty) assets.category,
    };
    return Column(
      children: [
        if (assets.api is CachedAssetsApi &&
            (assets.api as CachedAssetsApi).usingCache)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Cached assets · Connect to refresh availability.'),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                key: const Key('asset-search'),
                controller: _search,
                decoration: const InputDecoration(
                  labelText: 'Search assets',
                  hintText: 'Code, name, category or location',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) {
                  _debounce?.cancel();
                  _debounce = Timer(
                    const Duration(milliseconds: 350),
                    () => assets.filter(search: value),
                  );
                },
              ),
              const SizedBox(height: 8),
              DropdownButton<String>(
                key: const Key('category-filter'),
                value: assets.category,
                isExpanded: true,
                items: categories
                    .map(
                      (category) => DropdownMenuItem(
                        value: category,
                        child: Text(
                          category.isEmpty ? 'All categories' : category,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) assets.filter(category: value);
                },
              ),
              if (assets.isAdmin)
                DropdownButton<String>(
                  key: const Key('status-filter'),
                  value: assets.status,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All statuses')),
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'inactive',
                      child: Text('Inactive'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) assets.filter(status: value);
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: assets.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (assets.loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (assets.error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(assets.error!),
                        TextButton(
                          onPressed: assets.refresh,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                if (!assets.loading &&
                    assets.error == null &&
                    assets.assets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('No assets match your filters.'),
                  ),
                for (final asset in assets.assets)
                  Card(
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => AssetDetailScreen(id: asset.id),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              asset.assetCode,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              asset.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(asset.category),
                            Text(asset.location),
                            if (assets.isAdmin) ...[
                              const SizedBox(height: 6),
                              Text(
                                asset.isActive ? 'Active' : 'Inactive',
                                style: TextStyle(
                                  color: asset.isActive
                                      ? const Color(0xFF166534)
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                if (assets.hasMore)
                  TextButton(
                    onPressed: assets.loading
                        ? null
                        : () => assets.load(more: true),
                    child: const Text('Load more'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
