import 'dart:async';

import 'core/config/app_mode.dart';
import 'core/database/local_store_io.dart' show SqliteInspectionStore;
import 'demo/demo_database.dart';
import 'demo/demo_gateway.dart';
import 'demo/demo_secrets.dart';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/network/api_client.dart';
import 'core/network/api_gateway.dart';
import 'core/network/auth_interceptor.dart';
import 'core/services/health_api.dart';
import 'core/theme/app_theme.dart';
import 'features/preparation/preparation_provider.dart';
import 'core/native/native_services.dart';
import 'core/native/draft_storage.dart';
import 'core/database/local_record.dart';
import 'core/database/local_store.dart';
import 'core/storage/evidence_files.dart';
import 'features/synchronization/sync_provider.dart';
import 'features/inspections/inspections_api.dart';
import 'features/assets/services/cached_assets_api.dart';
import 'features/notifications/push_service.dart';
import 'features/dashboard/dashboard_provider.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/dashboard/dashboard_shell.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/services/auth_api.dart';
import 'features/auth/services/token_store.dart';
import 'features/auth/screens/role_screen.dart';
import 'features/auth/services/registration_store.dart';
import 'features/assets/providers/assets_provider.dart';
import 'features/assets/services/assets_api.dart';

void _noAction() {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppMode.demo) await PushService.instance.initialize();
  if (AppMode.demo) {
    try {
      final database = await DemoDatabase.open();
      runApp(AssetCareApp(demoDatabase: database));
    } catch (_) {
      runApp(
        MaterialApp(
          theme: createAppTheme(),
          home: const Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Demo storage could not be opened. Close and reopen AssetCare. Preserve application data.',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
  } else {
    runApp(const AssetCareApp());
  }
}

class AssetCareApp extends StatefulWidget {
  const AssetCareApp({
    super.key,
    this.healthApi,
    this.demoDatabase,
    this.apiGateway,
    this.authProvider,
    this.assetsApi,
    this.diagnosticsOnly = false,
  });
  final HealthApi? healthApi;
  final DemoDatabase? demoDatabase;
  final ApiGateway? apiGateway;
  final AuthProvider? authProvider;
  final AssetsApi? assetsApi;
  final bool diagnosticsOnly;

  @override
  State<AssetCareApp> createState() => _AssetCareAppState();
}

class _AssetCareAppState extends State<AssetCareApp>
    with WidgetsBindingObserver {
  late final Dio _dio;
  late final ApiGateway _gateway;
  late final AuthProvider _auth;
  late final AssetsApi _assets;
  String? _protectedIdentity;
  InspectionStore? _localStore;
  String? _localOwner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.diagnosticsOnly) return;
    _dio = AppMode.demo ? Dio() : createApiClient();
    if (AppMode.demo) {
      // Defensive guard: an accidentally introduced direct request cannot go online.
      _dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.reject(
              DioException(
                requestOptions: request,
                message: 'Network access is disabled in Demo Mode.',
              ),
            );
          },
        ),
      );
    }
    final tokenStore =
        widget.authProvider?.store ??
        (AppMode.demo
            ? SecureTokenStore(key: 'assetcare.demo.session_token')
            : createTokenStore());
    final gateway = _gateway =
        widget.apiGateway ??
        (AppMode.demo
            ? DemoGateway(
                _dio,
                widget.demoDatabase!,
                AndroidDemoSecrets(),
                tokenStore.read,
              )
            : ApiGateway(_dio));
    _auth =
        widget.authProvider ??
        AuthProvider(
          DioAuthApi(gateway),
          tokenStore,
          registrationStore: AppMode.demo
              ? RegistrationStore(
                  persistent: true,
                  key: 'assetcare.demo.registered_device',
                )
              : createRegistrationStore(),
          clearUserData: (owner) async {
            await DraftStorage().cleanupOwner(owner);
            await CameraService(PermissionService(), ownerId: owner).complete();
          },
        );
    _auth.addListener(_clearProtectedImages);
    _clearProtectedImages();
    _assets = widget.assetsApi ?? DioAssetsApi(gateway);
    if (!AppMode.demo) {
      _dio.interceptors.add(AuthInterceptor(_auth, _dio.options.baseUrl));
    }
    if (_auth.status == AuthStatus.restoring) unawaited(_auth.restoreSession());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!widget.diagnosticsOnly) {
      _auth.removeListener(_clearProtectedImages);
      if (widget.authProvider == null) _auth.dispose();
      _dio.close(force: true);
    }
    super.dispose();
  }

  void _clearProtectedImages() {
    final current = _auth.user == null
        ? null
        : '${_auth.user!.id}-${_auth.user!.roleLabel}-${_auth.generation}';
    if (_protectedIdentity != null && current != _protectedIdentity) {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      _localStore = null;
      _localOwner = null;
      if (!AppMode.demo && _auth.status != AuthStatus.locked) {
        unawaited(PushService.instance.endSession());
      }
    }
    _protectedIdentity = current;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.diagnosticsOnly &&
        state == AppLifecycleState.paused &&
        !NativeActivity.busy) {
      _auth.lock();
    }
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
      case AuthStatus.locked:
        return const TechnicianLogin(onBack: _noAction);
      case AuthStatus.signedOut:
      case AuthStatus.signingIn:
        return const RoleScreen();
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
            builder: AppMode.demo
                ? (context, child) => Column(
                    children: [
                      Material(
                        color: const Color(0xFF166534),
                        child: SafeArea(
                          bottom: false,
                          child: SizedBox(
                            width: double.infinity,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Demo Mode · Offline local data',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: child!),
                    ],
                  )
                : null,
            home: _home(auth),
          );
          if (auth.user != null) {
            final owner = auth.user!.id, generation = auth.generation;
            final cacheIdentity = '$owner-${auth.user!.roleLabel}';
            if (_localOwner != cacheIdentity || _localStore == null) {
              _localOwner = cacheIdentity;
              _localStore = RoleScopedInspectionStore(
                AppMode.demo
                    ? SqliteInspectionStore(
                        owner,
                        database: () async => widget.demoDatabase!.db,
                      )
                    : createInspectionStore(owner),
                auth.user!.roleLabel,
              );
            }
            final store = _localStore!;
            // This scope and the Navigator are discarded on logout/user change.
            app = ChangeNotifierProvider(
              key: ValueKey(identity),
              create: (_) => AssetsProvider(
                auth.user!.isAdmin || widget.assetsApi != null || AppMode.demo
                    ? _assets
                    : CachedAssetsApi(_assets, store),
                isAdmin: auth.user!.isAdmin,
              )..load(),
              child: app,
            );
            app = ChangeNotifierProvider(
              key: ValueKey('sync-$identity'),
              create: (_) => SyncProvider(
                store: store,
                transport: AppMode.demo
                    ? DemoInspectionTransport(_gateway as DemoGateway)
                    : DioInspectionTransport(_gateway),
                localOnly: AppMode.demo,
                listenConnectivity: !AppMode.demo,
                files: EvidenceFiles(
                  owner,
                  namespace: AppMode.demo ? 'demo-inspections' : 'inspections',
                ),
                authorized: () =>
                    _auth.user?.id == owner &&
                    _auth.generation == generation &&
                    _auth.status == AuthStatus.authenticated,
              )..initialize(),
              child: app,
            );
          }
          if (auth.user != null && !auth.user!.isAdmin) {
            app = ChangeNotifierProvider(
              key: ValueKey('preparation-$identity'),
              create: (_) => PreparationProvider(auth.user!.id),
              child: app,
            );
          }
          return Provider<ApiGateway>.value(value: _gateway, child: app);
        },
      ),
    );
  }
}
