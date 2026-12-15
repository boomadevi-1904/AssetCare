import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../shared/widgets/service_status_tile.dart';
import 'dashboard_provider.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dashboard = context.watch<DashboardProvider>();
    final colors = Theme.of(context).colorScheme;
    final statusText = switch (dashboard.status) {
      DashboardStatus.initial => 'Ready to check services',
      DashboardStatus.loading => 'Checking services…',
      DashboardStatus.success => 'Application ready',
      DashboardStatus.partialFailure => 'Services need attention',
      DashboardStatus.networkError => 'Connection needs attention',
    };

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 48).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: const Color(0xFFDCEEE1)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CircleAvatar(
                          radius: 42,
                          backgroundColor: const Color(0xFFE8F5EC),
                          child: Icon(
                            Icons.verified_outlined,
                            size: 48,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'AssetCare',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineLarge
                              ?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Asset Inspection & Maintenance',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: const Color(0xFF365642)),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Welcome to better asset care.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        const Divider(),
                        const SizedBox(height: 16),
                        if (dashboard.isLoading) ...[
                          const Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          statusText,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        ServiceStatusTile(
                          label: 'Backend API',
                          connection: dashboard.apiConnection,
                          loading: dashboard.isLoading,
                        ),
                        ServiceStatusTile(
                          label: 'PostgreSQL',
                          connection: dashboard.database,
                          loading: dashboard.isLoading,
                        ),
                        ServiceStatusTile(
                          label: 'MinIO storage',
                          connection: dashboard.storage,
                          loading: dashboard.isLoading,
                        ),
                        if (dashboard.message != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            dashboard.message!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: const Color(0xFF92400E)),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: dashboard.isLoading
                              ? null
                              : dashboard.refresh,
                          icon: const Icon(Icons.refresh),
                          label: Text(
                            dashboard.status == DashboardStatus.networkError
                                ? 'Retry'
                                : 'Refresh',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
