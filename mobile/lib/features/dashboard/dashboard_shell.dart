import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../assets/models/asset.dart';
import '../assets/providers/assets_provider.dart';
import '../assets/screens/asset_form_screen.dart';
import '../assets/screens/assets_screen.dart';
import '../auth/providers/auth_provider.dart';
import '../profile/profile_screen.dart';
import '../technicians/technicians_screen.dart';
import '../technicians/technician_overview.dart';
import '../scanner/scanner_screen.dart';
import '../preparation/preparation_provider.dart';
import '../preparation/preparation_screen.dart';
import '../inspections/workflow_screens.dart';
import '../inspections/workflow_repository.dart';
import '../synchronization/sync_screen.dart';
import '../synchronization/sync_provider.dart';
import '../settings/settings_screen.dart';
import 'business_overview.dart';
import '../notifications/push_service.dart';
import '../../core/network/api_gateway.dart';

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, required this.openDiagnostics});
  final VoidCallback openDiagnostics;
  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell>
    with WidgetsBindingObserver {
  int _index = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.pendingOpen.addListener(_notificationTap);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notificationTap();
      _resumePush();
    });
  }

  @override
  void dispose() {
    PushService.instance.pendingOpen.removeListener(_notificationTap);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _resumePush() async {
    if (AppMode.demo || !PushService.instance.available) return;
    final auth = context.read<AuthProvider>(),
        store = context.read<SyncProvider>().store;
    final owner = auth.user?.id, generation = auth.generation;
    try {
      final preferences = await store.cached('preferences');
      if (!mounted || !preferences.any((p) => p['enabled'] == true)) return;
      await PushService.instance.enable(
        context.read<ApiGateway>(),
        () =>
            auth.status == AuthStatus.authenticated &&
            auth.user?.id == owner &&
            auth.generation == generation,
        requestPermission: false,
      );
    } catch (_) {
      /* In-app notifications remain independent of push configuration. */
    }
  }

  void _notificationTap() {
    if (!mounted || PushService.instance.pendingOpen.value == null) return;
    PushService.instance.pendingOpen.value = null;
    _open(const RecordsScreen(kind: RecordKind.notifications));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final sync = context.read<SyncProvider>();
      if (!AppMode.demo && sync.autoSync) sync.sync();
    }
  }

  void _open(Widget screen) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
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
          TechnicianOverview(manage: () => setState(() => _index = 2)),
        ] else ...[
          Text('Employee ID: ${user.employeeId ?? 'Not provided'}'),
          FilledButton(
            onPressed: () => setState(() => _index = 2),
            child: const Text('Scan Asset'),
          ),
          if (context.watch<PreparationProvider>().hasDraft)
            OutlinedButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const PreparationScreen()),
              ),
              child: const Text('Inspection Preparation'),
            ),
          FilledButton.icon(
            onPressed: () => setState(() => _index = 1),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Browse Assets'),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => _open(const SyncScreen()),
            child: Text(
              AppMode.demo
                  ? 'Continue local draft'
                  : 'Continue Draft / Sync Now',
            ),
          ),
        ],
        const BusinessOverview(),
        Wrap(
          spacing: 8,
          children: [
            if (user.isAdmin)
              OutlinedButton.icon(
                onPressed: () => _open(
                  Scaffold(
                    appBar: AppBar(title: const Text('Reports')),
                    body: const SingleChildScrollView(
                      padding: EdgeInsets.all(24),
                      child: BusinessOverview(),
                    ),
                  ),
                ),
                icon: const Icon(Icons.bar_chart),
                label: const Text('Reports'),
              ),
            OutlinedButton.icon(
              onPressed: () =>
                  _open(const RecordsScreen(kind: RecordKind.inspections)),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(
                user.isAdmin ? 'Review Inspections' : 'Inspection History',
              ),
            ),
            if (!AppMode.demo)
              OutlinedButton.icon(
                onPressed: () =>
                    _open(const RecordsScreen(kind: RecordKind.maintenance)),
                icon: const Icon(Icons.build_outlined),
                label: Text(
                  user.isAdmin ? 'Maintenance' : 'Assigned Maintenance',
                ),
              ),
            OutlinedButton.icon(
              onPressed: () =>
                  _open(const RecordsScreen(kind: RecordKind.notifications)),
              icon: const Icon(Icons.notifications_outlined),
              label: const Text('Notifications'),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(const SettingsScreen()),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Settings'),
            ),
          ],
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          (user.isAdmin
              ? ['AssetCare', 'Assets', 'Technicians', 'Inspections', 'Profile']
              : ['AssetCare', 'Assets', 'Scan', 'History', 'Profile'])[_index],
        ),
      ),
      body: IndexedStack(
        index: _index,
        children: [
          home,
          const AssetsScreen(),
          if (user.isAdmin)
            _index == 2 ? const TechniciansScreen() : const SizedBox.shrink(),
          if (!user.isAdmin)
            _index == 2 ? const ScannerScreen() : const SizedBox.shrink(),
          _index == 3
              ? const RecordsScreen(kind: RecordKind.inspections)
              : const SizedBox.shrink(),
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
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            label: 'Assets',
          ),
          if (user.isAdmin)
            const NavigationDestination(
              icon: Icon(Icons.engineering_outlined),
              label: 'Technicians',
            ),
          if (!user.isAdmin)
            const NavigationDestination(
              icon: Icon(Icons.qr_code_scanner),
              label: 'Scan',
            ),
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            label: user.isAdmin ? 'Inspections' : 'History',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
