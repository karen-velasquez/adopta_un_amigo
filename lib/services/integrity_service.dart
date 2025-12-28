import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Servicio de Integridad de Datos - INTEGRIDAD (Tríada CIA)
///
/// Implementa:
/// - HMAC-SHA256 para verificación de integridad
/// - Detección de manipulación de datos
/// - Checksums para validar datos críticos
/// - Audit logging para trazabilidad
class IntegrityService {
  // Clave secreta para HMAC (en producción debe estar en variables de entorno)
  static const String _hmacKey = 'adopta_un_amigo_hmac_key_2025';

  /// Genera un HMAC para verificar la integridad de datos
  ///
  /// INTEGRIDAD: Permite detectar si los datos han sido modificados
  static String generateHMAC(String data) {
    final key = utf8.encode(_hmacKey);
    final bytes = utf8.encode(data);
    final hmac = Hmac(sha256, key);
    final digest = hmac.convert(bytes);
    return digest.toString();
  }

  /// Verifica la integridad de datos usando HMAC
  ///
  /// Returns true si los datos no han sido manipulados
  static bool verifyHMAC(String data, String storedHMAC) {
    final computedHMAC = generateHMAC(data);
    return computedHMAC == storedHMAC;
  }

  /// Genera un checksum SHA-256 para un archivo o dato
  static String generateChecksum(String data) {
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Genera un hash para datos críticos de usuario
  ///
  /// Útil para detectar cambios no autorizados en perfiles
  static String generateUserDataHash(Map<String, dynamic> userData) {
    // Serializa los datos de forma consistente
    final sortedKeys = userData.keys.toList()..sort();
    final dataString = sortedKeys.map((key) => '$key:${userData[key]}').join('|');
    return generateChecksum(dataString);
  }

  /// Verifica la integridad de datos de usuario
  static bool verifyUserDataIntegrity(
    Map<String, dynamic> userData,
    String storedHash,
  ) {
    final computedHash = generateUserDataHash(userData);
    return computedHash == storedHash;
  }

  /// Crea un registro de auditoría para acciones críticas
  ///
  /// INTEGRIDAD: Mantiene un log inmutable de acciones
  static AuditLog createAuditLog({
    required String userId,
    required String action,
    required String details,
    String? ipAddress,
  }) {
    final timestamp = DateTime.now();
    final logData = {
      'userId': userId,
      'action': action,
      'details': details,
      'timestamp': timestamp.toIso8601String(),
      'ipAddress': ipAddress ?? 'local',
    };

    final signature = generateHMAC(jsonEncode(logData));

    return AuditLog(
      userId: userId,
      action: action,
      details: details,
      timestamp: timestamp,
      ipAddress: ipAddress ?? 'local',
      signature: signature,
    );
  }

  /// Verifica la integridad de un log de auditoría
  static bool verifyAuditLog(AuditLog log) {
    final logData = {
      'userId': log.userId,
      'action': log.action,
      'details': log.details,
      'timestamp': log.timestamp.toIso8601String(),
      'ipAddress': log.ipAddress,
    };

    final computedSignature = generateHMAC(jsonEncode(logData));
    return computedSignature == log.signature;
  }

  /// Genera un token de integridad para sesiones
  ///
  /// Previene ataques de session hijacking
  static String generateSessionToken(String userId, DateTime loginTime) {
    final data = '$userId:${loginTime.millisecondsSinceEpoch}';
    return generateHMAC(data);
  }

  /// Verifica el token de sesión
  static bool verifySessionToken(
    String userId,
    DateTime loginTime,
    String storedToken,
  ) {
    final computedToken = generateSessionToken(userId, loginTime);
    return computedToken == storedToken;
  }
}

/// Modelo para registro de auditoría
class AuditLog {
  final String userId;
  final String action;
  final String details;
  final DateTime timestamp;
  final String ipAddress;
  final String signature; // HMAC signature para integridad

  AuditLog({
    required this.userId,
    required this.action,
    required this.details,
    required this.timestamp,
    required this.ipAddress,
    required this.signature,
  });

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId, // Snake_case para coincidir con columna DB
      'action': action,
      'details': details,
      'timestamp': timestamp.toIso8601String(),
      'ip_address': ipAddress, // Snake_case para coincidir con columna DB
      'signature': signature,
    };
  }

  factory AuditLog.fromJson(Map<String, dynamic> json) {
    return AuditLog(
      userId: json['user_id'] as String, // Snake_case
      action: json['action'] as String,
      details: json['details'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      ipAddress: json['ip_address'] as String, // Snake_case
      signature: json['signature'] as String,
    );
  }
}
