import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// Servicio de Encriptación - CONFIDENCIALIDAD (Tríada CIA)
///
/// Implementa:
/// - Hasheo seguro de contraseñas con PBKDF2
/// - Generación de salt aleatorio
/// - Validación de fortaleza de contraseñas
/// - Protección contra ataques de fuerza bruta
class EncryptionService {
  // Constantes de seguridad
  static const int _saltLength = 32;
  static const int _iterations = 10000; // PBKDF2 iterations

  /// Genera un salt aleatorio criptográficamente seguro
  static String generateSalt() {
    final random = Random.secure();
    final saltBytes = List<int>.generate(
      _saltLength,
      (_) => random.nextInt(256),
    );
    return base64Encode(saltBytes);
  }

  /// Hashea una contraseña usando PBKDF2 con salt
  ///
  /// CONFIDENCIALIDAD: Las contraseñas nunca se almacenan en texto plano
  static String hashPassword(String password, String salt) {
    final saltBytes = base64Decode(salt);
    final passwordBytes = utf8.encode(password);

    // Simulación de PBKDF2 con múltiples iteraciones de HMAC-SHA256
    var result = passwordBytes + saltBytes;
    for (int i = 0; i < _iterations; i++) {
      final hmac = Hmac(sha256, saltBytes);
      result = hmac.convert(result).bytes;
    }

    return base64Encode(result);
  }

  /// Verifica si una contraseña coincide con el hash almacenado
  static bool verifyPassword(String password, String storedHash, String salt) {
    final computedHash = hashPassword(password, salt);
    return computedHash == storedHash;
  }

  /// Valida la fortaleza de una contraseña
  /// Requisitos:
  /// - Mínimo 12 caracteres
  /// - Al menos una mayúscula
  /// - Al menos una minúscula
  /// - Al menos un número
  /// - Al menos un carácter especial
  static PasswordValidationResult validatePasswordStrength(String password) {
    final errors = <String>[];

    if (password.length < 12) {
      errors.add('La contraseña debe tener al menos 12 caracteres');
    }

    if (!password.contains(RegExp(r'[A-Z]'))) {
      errors.add('Debe contener al menos una letra mayúscula');
    }

    if (!password.contains(RegExp(r'[a-z]'))) {
      errors.add('Debe contener al menos una letra minúscula');
    }

    if (!password.contains(RegExp(r'[0-9]'))) {
      errors.add('Debe contener al menos un número');
    }

    if (!password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'))) {
      errors.add('Debe contener al menos un carácter especial (!@#\$%^&*...)');
    }

    // Verificar contraseñas comunes
    final commonPasswords = [
      '12345678',
      'password',
      'Password1!',
      '1234',
      'qwerty',
      'abc123',
      'password123',
      '11111111',
      'iloveyou',
    ];

    if (commonPasswords.contains(password)) {
      errors.add('Esta contraseña es demasiado común. Elige una más segura');
    }

    return PasswordValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      strength: _calculateStrength(password),
    );
  }

  /// Calcula el nivel de fortaleza de la contraseña
  static PasswordStrength _calculateStrength(String password) {
    int score = 0;

    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    if (password.length >= 16) score++;
    if (password.contains(RegExp(r'[a-z]'))) score++;
    if (password.contains(RegExp(r'[A-Z]'))) score++;
    if (password.contains(RegExp(r'[0-9]'))) score++;
    if (password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'))) score++;

    if (score <= 3) return PasswordStrength.weak;
    if (score <= 5) return PasswordStrength.medium;
    return PasswordStrength.strong;
  }

  /// Genera una contraseña aleatoria segura
  static String generateSecurePassword({int length = 16}) {
    const charset =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*()';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }
}

/// Resultado de validación de contraseña
class PasswordValidationResult {
  final bool isValid;
  final List<String> errors;
  final PasswordStrength strength;

  PasswordValidationResult({
    required this.isValid,
    required this.errors,
    required this.strength,
  });
}

/// Niveles de fortaleza de contraseña
enum PasswordStrength { weak, medium, strong }
