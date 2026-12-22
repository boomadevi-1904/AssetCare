enum UserRole { admin, technician }

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phoneNumber,
    this.employeeId,
    this.deviceId,
  });
  final String? phoneNumber, employeeId, deviceId;
  final String id;
  final String name;
  final String email;
  final UserRole role;
  bool get isAdmin => role == UserRole.admin;
  String get roleLabel => isAdmin ? 'ADMIN' : 'TECHNICIAN';
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'role': roleLabel,
    'phoneNumber': phoneNumber,
    'employeeId': employeeId,
    'deviceId': deviceId,
  };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    if ([
      'id',
      'name',
    ].any((key) => json[key] is! String || (json[key] as String).isEmpty)) {
      throw const FormatException('Invalid user response.');
    }
    final role = switch (json['role']) {
      'ADMIN' => UserRole.admin,
      'TECHNICIAN' => UserRole.technician,
      _ => throw const FormatException('Invalid role.'),
    };
    return AppUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String?,
      employeeId: json['employeeId'] as String?,
      deviceId: json['deviceId'] as String?,
      role: role,
    );
  }
}

class AuthResult {
  const AuthResult(this.accessToken, this.user);
  final String accessToken;
  final AppUser user;
  factory AuthResult.fromJson(Map<String, dynamic> json) {
    if (json['accessToken'] is! String ||
        (json['accessToken'] as String).isEmpty ||
        (json['accessToken'] as String).length > 4096 ||
        json['user'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid login response.');
    }
    return AuthResult(
      json['accessToken'] as String,
      AppUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}
