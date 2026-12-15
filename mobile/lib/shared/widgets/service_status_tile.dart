import 'package:material_ui/material_ui.dart';

import '../../core/services/health_models.dart';

class ServiceStatusTile extends StatelessWidget {
  const ServiceStatusTile({
    super.key,
    required this.label,
    required this.connection,
    this.loading = false,
  });

  final String label;
  final ServiceConnection connection;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final connected = connection == ServiceConnection.connected;
    final unknown = connection == ServiceConnection.unknown;
    final color = connected
        ? const Color(0xFF166534)
        : unknown
        ? const Color(0xFF6B7280)
        : const Color(0xFFB45309);
    final text = switch (connection) {
      ServiceConnection.connected => 'Connected',
      ServiceConnection.unavailable => 'Unavailable',
      ServiceConnection.timeout => 'Timed out',
      ServiceConnection.unknown => loading ? 'Checking…' : 'Not checked',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(
              connected
                  ? Icons.check_circle_outline
                  : unknown
                  ? Icons.radio_button_unchecked
                  : Icons.error_outline,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
