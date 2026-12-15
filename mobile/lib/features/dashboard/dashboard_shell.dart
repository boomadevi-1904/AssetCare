import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../assets/models/asset.dart';
import '../assets/providers/assets_provider.dart';
import '../assets/screens/asset_form_screen.dart';
import '../assets/screens/assets_screen.dart';
import '../auth/providers/auth_provider.dart';
import '../profile/profile_screen.dart';

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, required this.openDiagnostics});
  final VoidCallback openDiagnostics;
  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _index = 0;
  Future<void> _add() async {
    final asset = await Navigator.of(
      context,
    ).push<Asset>(MaterialPageRoute(builder: (_) => const AssetFormScreen()));
    if (mounted && asset != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Asset created.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final assets = context.watch<AssetsProvider>();
    final home = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Welcome, ${user.name}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Chip(label: Text(user.roleLabel)),
        ),
        const SizedBox(height: 12),
        Text(
          user.isAdmin ? 'Admin dashboard' : 'Technician dashboard',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 20),
        if (user.isAdmin) ...[
          if (assets.loading)
            const Center(child: CircularProgressIndicator())
          else if (assets.summary != null)
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Asset overview',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text('Total assets: ${assets.summary!['totalAssets']}'),
                    const SizedBox(height: 8),
                    Text('Active assets: ${assets.summary!['activeAssets']}'),
                    const SizedBox(height: 8),
                    Text(
                      'Inactive assets: ${assets.summary!['inactiveAssets']}',
                    ),
                  ],
                ),
              ),
            )
          else if (assets.error != null)
            Column(
              children: [
                Text(assets.error!),
                TextButton(
                  onPressed: assets.refresh,
                  child: const Text('Retry overview'),
                ),
              ],
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => setState(() => _index = 1),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Manage Assets'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Add Asset'),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed: () => setState(() => _index = 1),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Browse Assets'),
          ),
          const SizedBox(height: 24),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Coming next: scan asset QR codes and record inspections. Inspection submission is not yet implemented.',
              ),
            ),
          ),
        ],
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text(['AssetCare', 'Assets', 'Profile'][_index])),
      body: IndexedStack(
        index: _index,
        children: [
          home,
          const AssetsScreen(),
          ProfileScreen(openDiagnostics: widget.openDiagnostics),
        ],
      ),
      floatingActionButton: _index == 1 && user.isAdmin
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Add Asset'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            label: 'Assets',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
