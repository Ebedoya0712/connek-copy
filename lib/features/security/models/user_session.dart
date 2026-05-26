/// Sesión activa o histórica del usuario.
///
/// Refleja una fila de la tabla `user_sessions` que el backend gestiona.
class UserSession {
  final String id;
  final String? deviceName;     // ej: "iPhone 15 Pro"
  final String? deviceType;     // ios | android | web | desktop
  final String? userAgent;
  final String? ip;
  final String? location;       // ciudad, país (resolución backend)
  final DateTime createdAt;
  final DateTime? lastActiveAt;
  final DateTime? revokedAt;
  final bool isCurrent;         // true si es la sesión que está usando este dispositivo

  const UserSession({
    required this.id,
    this.deviceName,
    this.deviceType,
    this.userAgent,
    this.ip,
    this.location,
    required this.createdAt,
    this.lastActiveAt,
    this.revokedAt,
    this.isCurrent = false,
  });

  bool get isActive => revokedAt == null;

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      id: json['id'].toString(),
      deviceName: _str(json['device_name']),
      deviceType: _str(json['device_type']),
      userAgent: _str(json['user_agent']),
      ip: _str(json['ip']),
      location: _str(json['location']),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      lastActiveAt: json['last_active_at'] != null
          ? DateTime.tryParse(json['last_active_at'].toString())
          : null,
      revokedAt: json['revoked_at'] != null
          ? DateTime.tryParse(json['revoked_at'].toString())
          : null,
      isCurrent: json['is_current'] == true,
    );
  }

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }
}
