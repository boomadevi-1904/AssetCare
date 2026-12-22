import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';
import '../../core/native/native_services.dart';
import '../auth/providers/auth_provider.dart';
import '../notifications/push_service.dart';
import '../inspections/workflow_repository.dart';
import '../inspections/workflow_screens.dart';
import '../synchronization/sync_screen.dart';
import '../synchronization/sync_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncProvider>(),
        auth = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings and privacy')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const ListTile(
            title: Text('AssetCare'),
            subtitle: Text('AssetCare 0.3.0+3 · debug development build'),
          ),
          if (!AppMode.demo)
            ListenableBuilder(
              listenable: PushService.instance,
              builder: (context, _) => Column(
                children: [
                  ListTile(
                    title: const Text('Notifications'),
                    subtitle: Text(PushService.instance.status),
                  ),
                  FilledButton(
                    onPressed: PushService.instance.available
                        ? () async {
                            final owner = auth.user!.id,
                                generation = auth.generation;
                            await PushService.instance.enable(
                              context.read<ApiGateway>(),
                              () =>
                                  auth.status == AuthStatus.authenticated &&
                                  auth.user?.id == owner &&
                                  auth.generation == generation,
                            );
                            if (context.mounted &&
                                auth.user?.id == owner &&
                                auth.generation == generation) {
                              await sync.store.cache('preferences', 'push', {
                                'enabled': PushService.instance.enabled,
                              });
                            }
                          }
                        : null,
                    child: const Text('Enable push / check permission'),
                  ),
                ],
              ),
            ),
          TextButton(
            onPressed: () => PermissionService().settings(),
            child: const Text('Android permission settings'),
          ),
          ListTile(
            title: const Text('Notification center'),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    const RecordsScreen(kind: RecordKind.notifications),
              ),
            ),
          ),
          if (!AppMode.demo)
            ListTile(
              title: const Text('Maintenance'),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const RecordsScreen(kind: RecordKind.maintenance),
                ),
              ),
            ),
          if (!auth.user!.isAdmin)
            ListTile(
              title: Text(
                AppMode.demo ? 'Local drafts' : 'Synchronization center',
              ),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const SyncScreen()),
              ),
            ),
          if (!AppMode.demo)
            SwitchListTile(
              title: const Text('Automatic foreground synchronization'),
              value: sync.autoSync,
              onChanged: sync.setAutoSync,
            ),
          Text(
            'Local records: ${sync.records.length}\nPrivate storage: ${sync.store.persistent ? 'SQLite and application-private photos' : 'Memory only (Chrome)'}\nSQLite is not encrypted. Android application isolation and disabled backups protect ordinary access. A rooted or compromised device is outside this MVP threat model.',
          ),
          const SizedBox(height: 16),
          const Text(
            'Camera and foreground location are requested on use. No background location tracking or biometric templates are collected. Evidence photos remain private and are submitted only when queued.',
          ),
          const SizedBox(height: 16),
          const Text(
            'App lock hides protected screens and requires PIN or eligible biometric unlock. Logout revokes the current session while preserving registration. Device deregistration requires a new ADMIN activation. Account deactivation is controlled by ADMIN. Pending inspections remain isolated for their owner and are never silently discarded.',
          ),
          const SizedBox(height: 16),
          Text(
            AppMode.demo
                ? 'Demo Mode works offline. SQLite business records and private photos survive restart and role changes. Android secure storage holds local authentication data. Clearing app storage or uninstalling removes demo data. No push or server synchronization is used.'
                : 'Offline access requires a previously validated, unexpired session plus enabled biometrics. It lasts at most four hours since validation and never beyond JWT expiry. Server revocation cannot be detected offline. Reconnection and successful authorization are required to synchronize. Reinstalling or clearing application storage destroys local pending work.',
          ),
        ],
      ),
    );
  }
}
