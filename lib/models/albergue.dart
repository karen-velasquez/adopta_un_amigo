/// Modelo de Albergue con Seguridad Mejorada
///
/// Implementa Tríada CIA + MFA:
/// - CONFIDENCIALIDAD: Password hasheado con salt
/// - INTEGRIDAD: Campos de auditoría y verificación
/// - DISPONIBILIDAD: Control de acceso
/// - MFA: Autenticación multifactor opcional
import '../services/aes_encryption_service.dart';

class Albergue {
  /// Getter para exponer el valor cifrado de contacto (solo para uso interno)
  String get contacto => _contactoCifrado;
  final int? id;
  final String nombre;
  final String usuario;
  final String password; // Hash PBKDF2, no texto plano
  final String _contactoCifrado;

  // Campos de seguridad - CONFIDENCIALIDAD
  final String passwordSalt; // Salt único para hasheo
  final DateTime? lastPasswordChange; // Última actualización de contraseña

  // Campos MFA - Autenticación Multifactor
  final bool mfaEnabled; // Si el usuario tiene MFA activado
  final DateTime? mfaEnabledAt; // Cuándo se activó MFA

  // Campos de auditoría - INTEGRIDAD
  final DateTime createdAt; // Fecha de creación
  final DateTime? lastLogin; // Último login exitoso
  final int failedLoginAttempts; // Intentos fallidos (para rate limiting)
  final DateTime? accountLockedUntil; // Bloqueo temporal

  Albergue({
    this.id,
    required this.nombre,
    required this.usuario,
    required this.password,
    required String contacto,
    required this.passwordSalt,
    this.lastPasswordChange,
    this.mfaEnabled = false,
    this.mfaEnabledAt,
    DateTime? createdAt,
    this.lastLogin,
    this.failedLoginAttempts = 0,
    this.accountLockedUntil,
  }) : createdAt = createdAt ?? DateTime.now(),
       _contactoCifrado = contacto;

  /// Devuelve el contacto descifrado (async)
  Future<String> getContacto() async {
    if (_contactoCifrado.isEmpty) return '';
    return await AESEncryptionService.decryptText(_contactoCifrado);
  }

  factory Albergue.fromMap(Map<String, dynamic> map) {
    return Albergue(
      id: map['id'] as int?,
      nombre: map['nombre'] as String,
      usuario: map['usuario'] as String,
      password: map['password'] as String,
      contacto: map['contacto'] as String? ?? '',
      passwordSalt: map['password_salt'] as String? ?? '',
      lastPasswordChange:
          map['last_password_change'] != null
              ? DateTime.parse(map['last_password_change'] as String)
              : null,
      mfaEnabled: (map['mfa_enabled'] as int? ?? 0) == 1,
      mfaEnabledAt:
          map['mfa_enabled_at'] != null
              ? DateTime.parse(map['mfa_enabled_at'] as String)
              : null,
      createdAt:
          map['created_at'] != null
              ? DateTime.parse(map['created_at'] as String)
              : DateTime.now(),
      lastLogin:
          map['last_login'] != null
              ? DateTime.parse(map['last_login'] as String)
              : null,
      failedLoginAttempts: map['failed_login_attempts'] as int? ?? 0,
      accountLockedUntil:
          map['account_locked_until'] != null
              ? DateTime.parse(map['account_locked_until'] as String)
              : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nombre': nombre,
      'usuario': usuario,
      'password': password,
      'contacto': _contactoCifrado,
      'password_salt': passwordSalt,
      'last_password_change': lastPasswordChange?.toIso8601String(),
      'mfa_enabled': mfaEnabled ? 1 : 0,
      'mfa_enabled_at': mfaEnabledAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'last_login': lastLogin?.toIso8601String(),
      'failed_login_attempts': failedLoginAttempts,
      'account_locked_until': accountLockedUntil?.toIso8601String(),
    };
  }

  Albergue copyWith({
    int? id,
    String? nombre,
    String? usuario,
    String? password,
    String? contacto,
    String? passwordSalt,
    DateTime? lastPasswordChange,
    bool? mfaEnabled,
    DateTime? mfaEnabledAt,
    DateTime? createdAt,
    DateTime? lastLogin,
    int? failedLoginAttempts,
    DateTime? accountLockedUntil,
  }) {
    return Albergue(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      usuario: usuario ?? this.usuario,
      password: password ?? this.password,
      contacto: contacto ?? this.contacto,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      lastPasswordChange: lastPasswordChange ?? this.lastPasswordChange,
      mfaEnabled: mfaEnabled ?? this.mfaEnabled,
      mfaEnabledAt: mfaEnabledAt ?? this.mfaEnabledAt,
      createdAt: createdAt ?? this.createdAt,
      lastLogin: lastLogin ?? this.lastLogin,
      failedLoginAttempts: failedLoginAttempts ?? this.failedLoginAttempts,
      accountLockedUntil: accountLockedUntil ?? this.accountLockedUntil,
    );
  }

  /// Verifica si la cuenta está bloqueada
  bool get isLocked {
    if (accountLockedUntil == null) return false;
    return DateTime.now().isBefore(accountLockedUntil!);
  }

  /// Verifica si la contraseña es antigua y debe cambiarse
  bool get shouldChangePassword {
    if (lastPasswordChange == null) return true;
    final daysSinceChange =
        DateTime.now().difference(lastPasswordChange!).inDays;
    return daysSinceChange > 90; // Cambiar cada 90 días
  }
}
