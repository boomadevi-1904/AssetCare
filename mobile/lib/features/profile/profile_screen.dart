import '../../core/config/app_mode.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/providers/auth_provider.dart';
import '../settings/settings_screen.dart';
import '../synchronization/sync_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.openDiagnostics});
  final VoidCallback openDiagnostics;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user!;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          Icons.account_circle_outlined,
          size: 72,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 20),
        Text(
          user.name,
          style: Theme.of(context).textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          user.isAdmin ? user.email : user.phoneNumber ?? '',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(user.roleLabel, textAlign: TextAlign.center),
        const SizedBox(height: 24),
        const Divider(),
        const ListTile(
          title: Text('Application version'),
          subtitle: Text('0.3.0+3'),
        ),
        if (!AppMode.demo)
          ListTile(
            title: const Text('Development diagnostics'),
            subtitle: const Text('API, database and storage status'),
            leading: const Icon(Icons.monitor_heart_outlined),
            onTap: openDiagnostics,
          ),
        if (!user.isAdmin) ...[
          ListTile(
            title: Text(
              AppMode.demo ? 'Local drafts' : 'Synchronization center',
            ),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const SyncScreen()),
            ),
          ),
          SwitchListTile(
            title: const Text('Biometric session unlock'),
            subtitle: const Text(
              'Unlocks an existing valid session. Expired or logged-out sessions require PIN.',
            ),
            value: auth.biometricEnabled,
            onChanged: auth.enableBiometrics,
          ),
          OutlinedButton(onPressed: auth.lock, child: const Text('Lock App')),
          ListTile(
            title: const Text('Employee ID'),
            subtitle: Text(user.employeeId ?? 'Not provided'),
          ),
          ListTile(
            title: const Text('Registered device'),
            subtitle: Text(
              auth.registration?['deviceId'] as String? ?? 'Unavailable',
            ),
          ),
          OutlinedButton(
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Deregister Device?'),
                  content: const Text(
                    AppMode.demo
                        ? 'Local registration will be revoked. A new ADMIN code and PIN setup will be required.'
                        : AppMode.demo
                        ? 'Local registration will be revoked. A new ADMIN code and PIN setup will be required.'
                        : 'Server access will be revoked. A new ADMIN code and PIN setup will be required.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Deregister'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) await auth.deregister();
            },
            child: const Text('Deregister Device'),
          ),
          if (auth.message != null) Text(auth.message!),
        ],
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: auth.busy ? null : auth.logout,
          icon: const Icon(Icons.logout),
          label: const Text('Logout'),
        ),
        const SizedBox(height: 16),
        ListTile(
          title: const Text('Settings and privacy'),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
        ),
        const Text(
          AppMode.demo
              ? 'Logout preserves demo records, photos and technician registration on this device.'
              : 'Logout requests server session revocation and removes the session token. Technician device registration and owner-isolated pending inspections are preserved.',
        ),
      ],
    );
  }
}
