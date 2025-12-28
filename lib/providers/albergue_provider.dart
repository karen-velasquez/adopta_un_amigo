import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/albergue.dart';
import '../database/db_helper.dart';
import '../services/encryption_service.dart';
import '../services/aes_encryption_service.dart';
import '../utils/input_sanitizer.dart';
import '../services/rate_limit_service.dart';
import '../services/integrity_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Provider de Albergue con Seguridad Implementada
///
/// Tríada CIA + MFA:
/// - CONFIDENCIALIDAD: Validación de contraseñas fuertes + hasheo
/// - INTEGRIDAD: Logging de auditoría
/// - DISPONIBILIDAD: Rate limiting
/// - MFA: Soporte para autenticación multifactor
class AlbergueNotifier extends StateNotifier<Albergue?> {
  AlbergueNotifier() : super(null);

  /// Devuelve el rol del usuario autenticado (o null)
  Future<String?> getRolActual() async {
    if (state?.id == null) return null;
    return await DBHelper.obtenerRol(state!.id!);
  }

  /// Registra un nuevo albergue con seguridad mejorada
  ///
  /// CONFIDENCIALIDAD: Valida fortaleza de contraseña y genera hash seguro
  Future<RegistroResult> registrarAlbergue(
    String nombre,
    String usuario,
    String password,
    String contacto,
  ) async {
    try {
      // 1. Validar fortaleza de contraseña - CONFIDENCIALIDAD
      final validationResult = EncryptionService.validatePasswordStrength(
        password,
      );

      if (!validationResult.isValid) {
        return RegistroResult(
          success: false,
          message: validationResult.errors.first,
          errors: validationResult.errors,
        );
      }

      // 2. Generar salt y hashear contraseña - CONFIDENCIALIDAD
      final salt = EncryptionService.generateSalt();
      final hashedPassword = EncryptionService.hashPassword(password, salt);

      // 2b. Verificar si el usuario ya existe y abortar registro si es así
      final existe = await DBHelper.existeUsuario(usuario);
      if (existe) {
        return RegistroResult(
          success: false,
          message: 'El nombre de usuario ya está en uso',
        );
      }

      // Sanitizar entradas
      final safeNombre = InputSanitizer.sanitizeText(nombre);
      final safeUsuario = InputSanitizer.sanitizeUsername(usuario);
      final safeContacto = InputSanitizer.sanitizeText(contacto);
      // 3. Cifrar contacto antes de guardar
      final contactoCifrado = await AESEncryptionService.encryptText(
        safeContacto,
      );
      // 4. Crear albergue con datos de seguridad
      final nuevo = Albergue(
        nombre: safeNombre,
        usuario: safeUsuario,
        password: hashedPassword, // Hash, no texto plano
        contacto: contactoCifrado,
        passwordSalt: salt,
        lastPasswordChange: DateTime.now(),
        createdAt: DateTime.now(),
        mfaEnabled: false,
        failedLoginAttempts: 0,
      );

      // 5. Insertar en base de datos
      final res = await DBHelper.insertarAlbergue(nuevo);

      // 5. Guardar contraseña en historial si registro exitoso
      if (res > 0) {
        final albergueId = await DBHelper.database.then((db) async {
          final result = await db.query(
            'albergues',
            where: 'usuario = ?',
            whereArgs: [usuario],
          );
          if (result.isNotEmpty) return result.first['id'] as int;
          return null;
        });
        if (albergueId != null) {
          try {
            await DBHelper.guardarPasswordEnHistorial(albergueId, hashedPassword);
          } catch (e) {
            // Si falla el historial (tabla no existe), continuar sin error
            debugPrint('Advertencia: No se pudo guardar en historial de contraseñas: $e');
          }
          // Asignar rol 'albergue' automáticamente
          await DBHelper.insertarRolesBase();
          await DBHelper.asignarRol(albergueId, 'albergue');
        }
      }

      if (res == -1) {
        return RegistroResult(
          success: false,
          message: 'El nombre de usuario ya está en uso',
        );
      } else if (res > 0) {
        // 5. Log de auditoría - INTEGRIDAD
        final auditLog = IntegrityService.createAuditLog(
          userId: usuario,
          action: 'REGISTRO',
          details: 'Nuevo albergue registrado: $nombre',
        );
        await DBHelper.insertarAuditLog(auditLog.toJson());

        return RegistroResult(
          success: true,
          message: 'Cuenta creada exitosamente',
        );
      } else {
        return RegistroResult(
          success: false,
          message: 'Error al crear la cuenta',
        );
      }
    } catch (e, st) {
      debugPrint('Error técnico al registrar albergue: $e');
      debugPrint('Stacktrace: $st');
      if (kDebugMode) {
        // Mostrar el error técnico en consola para diagnóstico
        print('Error técnico al registrar albergue: $e');
        print('Stacktrace: $st');
      }
      // Log interno, mensaje genérico al usuario
      return RegistroResult(
        success: false,
        message: 'Ocurrió un error inesperado. Intenta nuevamente.',
      );
    }
  }

  /// Login con rate limiting y MFA
  ///
  /// DISPONIBILIDAD: Verifica rate limits antes de intentar login
  /// CONFIDENCIALIDAD: Verifica hash de contraseña
  /// MFA: Retorna si requiere verificación adicional
  Future<LoginResult> login(String usuario, String password) async {
    try {
      // 1. Verificar rate limiting - DISPONIBILIDAD
      final rateLimitResult = RateLimitService.canAttemptLogin(usuario);
      if (!rateLimitResult.allowed) {
        return LoginResult(
          success: false,
          message: rateLimitResult.userFriendlyMessage,
          isRateLimited: true,
          waitTimeSeconds: rateLimitResult.waitTimeSeconds,
        );
      }

      // 2. Registrar intento de login - DISPONIBILIDAD
      RateLimitService.recordLoginAttempt(usuario);

      // 3. Intentar login (verifica hash de contraseña)
      final albergue = await DBHelper.loginAlbergue(usuario, password);
      if (albergue == null) {
        // Login fallido
        await DBHelper.incrementarIntentosFallidos(usuario);
        // Log de auditoría - INTEGRIDAD
        final auditLog = IntegrityService.createAuditLog(
          userId: usuario,
          action: 'LOGIN_FALLIDO',
          details: 'Intento de login fallido',
        );
        await DBHelper.insertarAuditLog(auditLog.toJson());
        return LoginResult(
          success: false,
          message: 'Usuario o contraseña incorrectos',
        );
      }

      // 4. Verificar si la cuenta está bloqueada
      if (albergue.isLocked) {
        return LoginResult(
          success: false,
          message: 'Cuenta bloqueada temporalmente por seguridad',
          isLocked: true,
        );
      }

      // 5. Verificar expiración de contraseña (90 días)
      bool passwordExpired = false;
      if (albergue.lastPasswordChange == null ||
          DateTime.now().difference(albergue.lastPasswordChange!).inDays > 90) {
        passwordExpired = true;
      }

      // 6. Login exitoso - limpiar rate limit
      RateLimitService.clearLoginAttempts(usuario);

      // 7. Actualizar último login - INTEGRIDAD
      await DBHelper.actualizarUltimoLogin(albergue.id!);

      // 8. Log de auditoría exitoso - INTEGRIDAD
      final auditLog = IntegrityService.createAuditLog(
        userId: usuario,
        action: 'LOGIN_EXITOSO',
        details: 'Login exitoso',
      );
      await DBHelper.insertarAuditLog(auditLog.toJson());

      // 9. Verificar si requiere MFA
      if (albergue.mfaEnabled) {
        return LoginResult(
          success: true,
          message:
              passwordExpired
                  ? 'Contraseña expirada, debes cambiarla antes de continuar.'
                  : 'Verificación MFA requerida',
          requiresMFA: true,
          albergue: albergue,
          passwordExpired: passwordExpired,
        );
      }

      // 10. Login completo sin MFA
      state = albergue;
      return LoginResult(
        success: true,
        message:
            passwordExpired
                ? 'Contraseña expirada, debes cambiarla antes de continuar.'
                : 'Login exitoso',
        albergue: albergue,
        passwordExpired: passwordExpired,
      );
    } catch (e, st) {
      debugPrint('Error en login: $e');
      debugPrint('Stacktrace: $st');
      // Log interno, mensaje genérico al usuario
      return LoginResult(
        success: false,
        message: 'No se pudo iniciar sesión. Intenta nuevamente.',
      );
    }
  }

  /// Completa el login después de verificación MFA exitosa
  void completeMFALogin(Albergue albergue) {
    state = albergue;
  }

  /// Logout con auditoría y borrado seguro de claves
  Future<void> logout() async {
    if (state != null) {
      // Log de auditoría - INTEGRIDAD
      final auditLog = IntegrityService.createAuditLog(
        userId: state!.usuario,
        action: 'LOGOUT',
        details: 'Cierre de sesión',
      );
      await DBHelper.insertarAuditLog(auditLog.toJson());
    }
    // Borrar datos sensibles de almacenamiento seguro
    const storage = FlutterSecureStorage();
    await storage.deleteAll();
    state = null;
  }

  /// Actualiza el albergue en el estado
  void setAlbergue(Albergue albergue) {
    state = albergue;
  }

  /// Actualiza la información del albergue actual
  Future<bool> actualizarPerfil(Albergue albergue) async {
    try {
      final res = await DBHelper.actualizarAlbergue(albergue);
      if (res > 0) {
        state = albergue;

        // Log de auditoría - INTEGRIDAD
        final auditLog = IntegrityService.createAuditLog(
          userId: albergue.usuario,
          action: 'ACTUALIZAR_PERFIL',
          details: 'Perfil actualizado',
        );
        await DBHelper.insertarAuditLog(auditLog.toJson());

        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error al actualizar perfil: $e');
      // No mostrar detalles técnicos al usuario
      return false;
    }
  }
}

/// Resultado de registro
class RegistroResult {
  final bool success;
  final String message;
  final List<String>? errors;

  RegistroResult({required this.success, required this.message, this.errors});
}

/// Resultado de login
class LoginResult {
  final bool success;
  final String message;
  final bool requiresMFA;
  final bool isRateLimited;
  final bool isLocked;
  final int waitTimeSeconds;
  final Albergue? albergue;
  final bool passwordExpired;

  LoginResult({
    required this.success,
    required this.message,
    this.requiresMFA = false,
    this.isRateLimited = false,
    this.isLocked = false,
    this.waitTimeSeconds = 0,
    this.albergue,
    this.passwordExpired = false,
  });
}

final albergueProvider = StateNotifierProvider<AlbergueNotifier, Albergue?>((
  ref,
) {
  return AlbergueNotifier();
});
