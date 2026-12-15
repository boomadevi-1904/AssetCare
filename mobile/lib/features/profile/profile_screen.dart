import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/providers/auth_provider.dart';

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
        Text(user.email, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(user.roleLabel, textAlign: TextAlign.center),
        const SizedBox(height: 24),
        const Divider(),
        const ListTile(
          title: Text('Application version'),
          subtitle: Text('0.1.0+1'),
        ),
        ListTile(
          title: const Text('Development diagnostics'),
          subtitle: const Text('API, database and storage status'),
          leading: const Icon(Icons.monitor_heart_outlined),
          onTap: openDiagnostics,
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: auth.busy ? null : auth.logout,
          icon: const Icon(Icons.logout),
          label: const Text('Logout'),
        ),
        const SizedBox(height: 16),
        const Text(
          'Logout clears this device’s session. Issued access tokens expire on the server; local logout does not revoke them.',
        ),
      ],
    );
  }
}
