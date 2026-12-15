import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/network/api_client.dart';
import 'core/network/api_gateway.dart';
import 'core/network/auth_interceptor.dart';
import 'core/services/health_api.dart';
import 'core/theme/app_theme.dart';
import 'features/dashboard/dashboard_provider.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/dashboard/dashboard_shell.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/services/auth_api.dart';
import 'features/auth/services/token_store.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/assets/providers/assets_provider.dart';
import 'features/assets/services/assets_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AssetCareApp());
}

class AssetCareApp extends StatefulWidget {
  const AssetCareApp({
    super.key,
    this.healthApi,
    this.authProvider,
    this.assetsApi,
    this.diagnosticsOnly = false,
  });
  final HealthApi? healthApi;
  final AuthProvider? authProvider;
  final AssetsApi? assetsApi;
  final bool diagnosticsOnly;

  @override
  State<AssetCareApp> createState() => _AssetCareAppState();
}

class _AssetCareAppState extends State<AssetCareApp> {
  late final Dio _dio;
  late final AuthProvider _auth;
  late final AssetsApi _assets;

  @override
  void initState() {
    super.initState();
    if (widget.diagnosticsOnly) return;
    _dio = createApiClient();
    final gateway = ApiGateway(_dio);
    _auth =
        widget.authProvider ??
        AuthProvider(DioAuthApi(gateway), createTokenStore());
    _assets = widget.assetsApi ?? DioAssetsApi(gateway);
    _dio.interceptors.add(AuthInterceptor(_auth, _dio.options.baseUrl));
    if (_auth.status == AuthStatus.restoring) unawaited(_auth.restoreSession());
  }

  @override
  void dispose() {
    if (!widget.diagnosticsOnly) {
      if (widget.authProvider == null) _auth.dispose();
      _dio.close(force: true);
    }
    super.dispose();
  }

  Widget _diagnostics() => ChangeNotifierProvider(
    create: (_) =>
        DashboardProvider(widget.healthApi ?? DioHealthApi(createApiClient()))
          ..refresh(),
    child: const WelcomeScreen(),
  );

  Widget _home(AuthProvider auth) {
    switch (auth.status) {
      case AuthStatus.restoring:
      case AuthStatus.signingOut:
        return const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Checking your session…'),
              ],
            ),
          ),
        );
      case AuthStatus.restoreError:
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('AssetCare'),
                    const SizedBox(height: 16),
                    Text(
                      auth.message ?? 'Session verification is unavailable.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: auth.recover,
                      child: const Text('Retry session check'),
                    ),
                    TextButton(
                      onPressed: auth.logout,
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      case AuthStatus.signedOut:
      case AuthStatus.signingIn:
        return const LoginScreen();
      case AuthStatus.authenticated:
        return Builder(
          builder: (context) => DashboardShell(
            openDiagnostics: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Development diagnostics')),
                  body: _diagnostics(),
                ),
              ),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.diagnosticsOnly) {
      return MaterialApp(
        title: 'AssetCare',
        theme: createAppTheme(),
        home: _diagnostics(),
      );
    }
    return ChangeNotifierProvider.value(
      value: _auth,
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final identity = auth.user == null
              ? 'guest'
              : '${auth.user!.id}-${auth.user!.roleLabel}-${auth.generation}';
          Widget app = MaterialApp(
            key: ValueKey(identity),
            title: 'AssetCare',
            debugShowCheckedModeBanner: false,
            theme: createAppTheme(),
            home: _home(auth),
          );
          if (auth.user != null) {
            // This scope and the Navigator are discarded on logout/user change.
            app = ChangeNotifierProvider(
              key: ValueKey(identity),
              create: (_) =>
                  AssetsProvider(_assets, isAdmin: auth.user!.isAdmin)..load(),
              child: app,
            );
          }
          return app;
        },
      ),
    );
  }
}
