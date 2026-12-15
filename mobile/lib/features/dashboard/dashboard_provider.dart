import 'package:flutter/foundation.dart';

import '../../core/services/health_api.dart';
import '../../core/services/health_models.dart';

enum DashboardStatus { initial, loading, success, partialFailure, networkError }

class DashboardProvider extends ChangeNotifier {
  DashboardProvider(this._api);
  final HealthApi _api;
  bool _disposed = false;

  DashboardStatus status = DashboardStatus.initial;
  ServiceConnection apiConnection = ServiceConnection.unknown;
  ServiceConnection database = ServiceConnection.unknown;
  ServiceConnection storage = ServiceConnection.unknown;
  String? message;

  bool get isLoading => status == DashboardStatus.loading;

  Future<void> refresh() async {
    if (_disposed || isLoading) return;
    status = DashboardStatus.loading;
    apiConnection = database = storage = ServiceConnection.unknown;
    message = null;
    notifyListeners();
    try {
      await _api.fetchHealth();
      apiConnection = ServiceConnection.connected;
      final readiness = await _api.fetchReadiness();
      database = readiness.database;
      storage = readiness.storage;
      status = readiness.isReady
          ? DashboardStatus.success
          : DashboardStatus.partialFailure;
      if (!readiness.isReady) {
        message = 'The API is running, but a supporting service needs attention. Please retry shortly.';
      }
    } catch (error) {
      status = DashboardStatus.networkError;
      if (apiConnection != ServiceConnection.connected) {
        apiConnection = ServiceConnection.unavailable;
      }
      message = error is HealthApiException
          ? error.message
          : 'Unable to check application status. Please retry.';
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.close();
    super.dispose();
  }
}
