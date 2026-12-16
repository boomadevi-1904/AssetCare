import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_gateway.dart';

class TechnicianOverview extends StatefulWidget {
  const TechnicianOverview({super.key, required this.manage});
  final VoidCallback manage;
  @override
  State<TechnicianOverview> createState() => _TechnicianOverviewState();
}

class _TechnicianOverviewState extends State<TechnicianOverview> {
  Map<String, dynamic>? _summary;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final result = await context.read<ApiGateway>().request(
        '/api/technicians',
        query: {'pageSize': 1},
      );
      if (mounted) {
        setState(() {
          _summary = result['summary'] as Map<String, dynamic>;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Technician overview',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (_summary != null) ...[
            Text('Total technicians: ${_summary!['totalTechnicians']}'),
            Text('Active technicians: ${_summary!['activeTechnicians']}'),
            Text('Pending activation: ${_summary!['pendingActivation']}'),
          ] else if (_failed)
            TextButton(
              onPressed: _load,
              child: const Text('Retry technician overview'),
            )
          else
            const Text('Loading technician overview…'),
          TextButton(
            onPressed: widget.manage,
            child: const Text('Manage Technicians'),
          ),
          TextButton(
            onPressed: widget.manage,
            child: const Text('Add Technician shortcut'),
          ),
        ],
      ),
    ),
  );
}
