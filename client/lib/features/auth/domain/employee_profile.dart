import 'app_role.dart';

/// Trusted employee profile sourced from the Express API (`GET /api/v1/me`).
///
/// The role here always comes from the backend, never from Flutter state or
/// request payloads.
class EmployeeProfile {
  const EmployeeProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    this.phone,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String fullName;
  final String email;
  final AppRole role;
  final bool isActive;
  final String? phone;
  final String? createdAt;
  final String? updatedAt;

  factory EmployeeProfile.fromJson(Map<String, dynamic> json) {
    final role = AppRole.fromWire(json['role'] as String?);
    if (role == null) {
      throw const FormatException('Unrecognized employee role.');
    }

    return EmployeeProfile(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: role,
      isActive: json['isActive'] as bool? ?? false,
      phone: json['phone'] as String?,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}
