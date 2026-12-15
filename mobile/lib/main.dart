import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/network/api_client.dart';
import 'core/services/health_api.dart';
import 'core/theme/app_theme.dart';
import 'features/dashboard/dashboard_provider.dart';
import 'features/dashboard/dashboard_screen.dart';

void main() {
  runApp(const AssetCareApp());
}

class AssetCareApp extends StatelessWidget {
  const AssetCareApp({super.key, this.healthApi});
  final HealthApi? healthApi;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          DashboardProvider(healthApi ?? DioHealthApi(createApiClient()))
            ..refresh(),
      child: MaterialApp(
        title: 'AssetCare',
        debugShowCheckedModeBanner: false,
        theme: createAppTheme(),
        home: const WelcomeScreen(),
      ),
    );
  }
}
