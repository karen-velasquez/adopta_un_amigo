import '../services/aes_encryption_service.dart';

class Adoptante {
  final int? id;
  final String nombre;
  final String usuario;
  final String password;
  final String _contactoCifrado;
  final String passwordSalt;
  final DateTime? lastPasswordChange;
  final DateTime createdAt;
  final DateTime? lastLogin;
  final int failedLoginAttempts;
  final DateTime? accountLockedUntil;

  Adoptante({
    this.id,
    required this.nombre,
    required this.usuario,
    required this.password,
    required String contacto,
    required this.passwordSalt,
    this.lastPasswordChange,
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

  /// Crea un Adoptante desde un mapa (contacto cifrado)
  factory Adoptante.fromMap(Map<String, dynamic> map) {
    return Adoptante(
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

  /// Convierte el modelo a mapa (contacto cifrado)
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nombre': nombre,
      'usuario': usuario,
      'password': password,
      'contacto': _contactoCifrado,
      'password_salt': passwordSalt,
      'last_password_change': lastPasswordChange?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'last_login': lastLogin?.toIso8601String(),
      'failed_login_attempts': failedLoginAttempts,
      'account_locked_until': accountLockedUntil?.toIso8601String(),
    };
  }
}
