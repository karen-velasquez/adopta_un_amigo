import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/adoptante.dart';
import '../database/db_helper.dart';
import '../services/encryption_service.dart';
import '../services/aes_encryption_service.dart';
import '../utils/input_sanitizer.dart';
import '../services/integrity_service.dart';

class AdoptanteNotifier extends StateNotifier<Adoptante?> {
  AdoptanteNotifier() : super(null);

  Future<String?> registrarAdoptante(
    String nombre,
    String usuario,
    String password,
    String contacto,
  ) async {
    // Sanitizar entradas
    final safeNombre = InputSanitizer.sanitizeText(nombre);
    final safeUsuario = InputSanitizer.sanitizeUsername(usuario);
    final safeContacto = InputSanitizer.sanitizeText(contacto);

    final validation = EncryptionService.validatePasswordStrength(password);
    if (!validation.isValid) {
      return validation.errors.first;
    }
    final salt = EncryptionService.generateSalt();
    final hashedPassword = EncryptionService.hashPassword(password, salt);
    // Cifrar contacto antes de guardar
    final contactoCifrado = await AESEncryptionService.encryptText(
      safeContacto,
    );
    final nuevo = Adoptante(
      nombre: safeNombre,
      usuario: safeUsuario,
      password: hashedPassword,
      contacto: contactoCifrado,
      passwordSalt: salt,
      lastPasswordChange: DateTime.now(),
      createdAt: DateTime.now(),
      failedLoginAttempts: 0,
    );
    try {
      final db = await DBHelper.database;
      final existe = await db.query(
        'adoptantes',
        where: 'usuario = ?',
        whereArgs: [usuario],
      );
      if (existe.isNotEmpty) return 'El usuario ya existe';
      final id = await db.insert('adoptantes', nuevo.toMap());
      if (id > 0) {
        await DBHelper.insertarRolesBase();
        await DBHelper.asignarRol(id, 'adoptante');
        // Log de auditoría
        final auditLog = IntegrityService.createAuditLog(
          userId: safeUsuario,
          action: 'REGISTRO_ADOPTANTE',
          details: 'Nuevo adoptante registrado: $safeNombre',
        );
        await DBHelper.insertarAuditLog(auditLog.toJson());
        return null;
      }
      return 'No se pudo registrar el usuario. Intenta nuevamente.';
    } catch (e) {
      // Log interno, mensaje genérico al usuario
      return 'Ocurrió un error inesperado. Intenta nuevamente.';
    }
  }

  Future<String?> login(String usuario, String password) async {
    try {
      final db = await DBHelper.database;
      final res = await db.query(
        'adoptantes',
        where: 'usuario = ?',
        whereArgs: [usuario],
      );
      if (res.isEmpty) return 'Usuario o contraseña incorrectos';
      final adoptante = Adoptante.fromMap(res.first);
      final isValid = EncryptionService.verifyPassword(
        password,
        adoptante.password,
        adoptante.passwordSalt,
      );
      if (!isValid) return 'Usuario o contraseña incorrectos';

      // Actualizar último login y registrar acceso
      if (adoptante.id != null) {
        await DBHelper.actualizarUltimoLoginAdoptante(adoptante.id!);
      }

      state = adoptante;
      // Log de auditoría
      final auditLog = IntegrityService.createAuditLog(
        userId: usuario,
        action: 'LOGIN_ADOPTANTE',
        details: 'Login exitoso de adoptante',
      );
      await DBHelper.insertarAuditLog(auditLog.toJson());
      return null;
    } catch (e) {
      // Log interno, mensaje genérico al usuario
      return 'No se pudo iniciar sesión. Intenta nuevamente.';
    }
  }

  void logout() async {
    // Borrar datos sensibles de almacenamiento seguro
    const storage = FlutterSecureStorage();
    // Borra posibles claves de sesión, MFA, AES, etc.
    await storage.deleteAll();
    state = null;
  }
}

final adoptanteProvider = StateNotifierProvider<AdoptanteNotifier, Adoptante?>(
  (ref) => AdoptanteNotifier(),
);
