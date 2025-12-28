import 'package:otp/otp.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:math';
import 'dart:convert';

/// Servicio de MFA usando TOTP (compatible con Google Authenticator)
///
/// Genera códigos de 6 dígitos que cambian cada 30 segundos
/// Compatible con cualquier app de autenticación (Google Authenticator, Authy, etc.)
class MFAService {
  static const _storage = FlutterSecureStorage();
  static const _secretKey = 'mfa_secret_';
  static const _backupKey = 'mfa_backup_';

  /// Genera un secreto aleatorio para TOTP (Base32)
  static String generateSecret() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final random = Random.secure();
    return List.generate(32, (i) => chars[random.nextInt(chars.length)]).join();
  }

  /// Guarda el secreto MFA de forma segura
  static Future<void> saveSecret(int userId, String secret) async {
    await _storage.write(key: '$_secretKey$userId', value: secret);
  }

  /// Obtiene el secreto MFA almacenado
  static Future<String?> getSecret(int userId) async {
    return await _storage.read(key: '$_secretKey$userId');
  }

  /// Genera un código TOTP de 6 dígitos
  static String generateTOTP(String secret) {
    return OTP.generateTOTPCodeString(
      secret,
      DateTime.now().millisecondsSinceEpoch,
      length: 6,
      interval: 30,
      algorithm: Algorithm.SHA1,
      isGoogle: true,
    );
  }

  /// Verifica un código TOTP
  static bool verifyTOTP(String secret, String code) {
    final currentCode = generateTOTP(secret);
    // También verificar código anterior y siguiente (tolerancia de 30 segundos)
    final previousTime = DateTime.now().millisecondsSinceEpoch - 30000;
    final nextTime = DateTime.now().millisecondsSinceEpoch + 30000;

    final previousCode = OTP.generateTOTPCodeString(
      secret,
      previousTime,
      length: 6,
      interval: 30,
      algorithm: Algorithm.SHA1,
      isGoogle: true,
    );

    final nextCode = OTP.generateTOTPCodeString(
      secret,
      nextTime,
      length: 6,
      interval: 30,
      algorithm: Algorithm.SHA1,
      isGoogle: true,
    );

    return currentCode == code || previousCode == code || nextCode == code;
  }

  /// Genera URI para código QR (compatible con Google Authenticator)
  static String generateQRCodeURI(String secret, String accountName) {
    return 'otpauth://totp/AdoptaUnAmigo:$accountName?secret=$secret&issuer=AdoptaUnAmigo';
  }

  /// Elimina el secreto MFA
  static Future<void> deleteSecret(int userId) async {
    await _storage.delete(key: '$_secretKey$userId');
  }

  /// Genera una lista de códigos de recuperación (backup codes)
  /// Cada código es alfanumérico y debe guardarse en secure storage
  static List<String> generateBackupCodes({int count = 10, int length = 8}) {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // evitar ambigüedades
    final rnd = Random.secure();
    return List.generate(
      count,
      (_) =>
          List.generate(length, (_) => chars[rnd.nextInt(chars.length)]).join(),
    );
  }

  static Future<void> saveBackupCodes(int userId, List<String> codes) async {
    await _storage.write(
      key: '$_backupKey$userId',
      value: jsonEncode({'codes': codes}),
    );
  }

  static Future<List<String>> getBackupCodes(int userId) async {
    final raw = await _storage.read(key: '$_backupKey$userId');
    if (raw == null) return [];
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final codes = (map['codes'] as List).cast<String>();
      return codes;
    } catch (_) {
      return [];
    }
  }

  /// Verifica y consume (elimina) un backup code si es válido
  static Future<bool> verifyAndConsumeBackupCode(
    int userId,
    String code,
  ) async {
    final codes = await getBackupCodes(userId);
    final idx = codes.indexWhere((c) => c == code);
    if (idx == -1) return false;
    codes.removeAt(idx);
    await saveBackupCodes(userId, codes);
    return true;
  }

  /// Verifica si el usuario tiene MFA habilitado
  static Future<bool> hasMFAEnabled(int userId) async {
    final secret = await getSecret(userId);
    return secret != null && secret.isNotEmpty;
  }
}
