enum ServiceConnection { connected, unavailable, timeout, unknown }

ServiceConnection parseConnection(Object? value) {
  return switch (value) {
    'connected' => ServiceConnection.connected,
    'unavailable' => ServiceConnection.unavailable,
    'timeout' => ServiceConnection.timeout,
    _ => throw const FormatException('Invalid service status.'),
  };
}

class HealthResponse {
  const HealthResponse({required this.status, required this.service});

  final String status;
  final String service;

  factory HealthResponse.fromJson(Map<String, dynamic> json) {
    if (json['status'] != 'ok' || json['service'] != 'AssetCare API') {
      throw const FormatException('Invalid health response.');
    }
    return HealthResponse(
      status: json['status'] as String,
      service: json['service'] as String,
    );
  }
}

class ReadinessResponse {
  const ReadinessResponse({required this.database, required this.storage});

  final ServiceConnection database;
  final ServiceConnection storage;

  bool get isReady =>
      database == ServiceConnection.connected &&
      storage == ServiceConnection.connected;

  factory ReadinessResponse.fromJson(Map<String, dynamic> json) {
    final services = json['services'];
    if (services is! Map<String, dynamic>) {
      throw const FormatException('Invalid readiness response.');
    }
    final response = ReadinessResponse(
      database: parseConnection(services['database']),
      storage: parseConnection(services['storage']),
    );
    if (json['status'] != (response.isReady ? 'ready' : 'not_ready')) {
      throw const FormatException('Inconsistent readiness response.');
    }
    return response;
  }
}
