import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/db_helper.dart';
import 'integrity_service.dart';
import 'aes_encryption_service.dart';

/// Servicio de Copias de Seguridad - DISPONIBILIDAD (Tríada CIA)
///
/// Implementa:
/// - Backups automáticos y manuales de la base de datos
/// - Cifrado de backups (CONFIDENCIALIDAD)
/// - Verificación de integridad con HMAC (INTEGRIDAD)
/// - Versionado y rotación de backups antiguos
/// - Restauración de backups con validación
/// - Compresión de datos para optimizar almacenamiento
class BackupService {
  // Configuración de backups
  static const String _backupDirName = 'backups';
  static const int _maxBackups = 10; // Máximo de backups a mantener
  static const String _backupPrefix = 'adopta_backup_';
  static const String _metadataExtension = '.meta.json';
  static const String _backupExtension = '.db';
  static const String _lastBackupKey = 'last_automatic_backup_date';
  static const int _backupIntervalHours = 24; // Backup cada 24 horas

  /// Crea un backup manual de la base de datos
  ///
  /// DISPONIBILIDAD: Permite recuperación ante pérdida de datos
  /// CONFIDENCIALIDAD: Cifra los datos del backup
  /// INTEGRIDAD: Genera HMAC para verificar autenticidad
  static Future<BackupResult> createBackup({
    required String userId,
    String? description,
  }) async {
    try {
      // --- OWASP A04:2021 Control de Acceso (RBAC) ---
      final int? userIdInt = int.tryParse(userId);
      if (userIdInt == null) {
        return BackupResult(
          success: false,
          message: 'ID de usuario inválido para control de acceso',
        );
      }
      final rol = await DBHelper.obtenerRol(userIdInt);
      if (rol != 'admin' && rol != 'albergue') {
        return BackupResult(
          success: false,
          message: 'No autorizado para crear backups',
        );
      }

      // 1. Obtener directorio de backups
      final backupDir = await _getBackupDirectory();

      // 2. Crear nombre único con timestamp
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupName = '$_backupPrefix$timestamp';
      final backupPath = path.join(
        backupDir.path,
        '$backupName$_backupExtension',
      );
      final metadataPath = path.join(
        backupDir.path,
        '$backupName$_metadataExtension',
      );

      // 3. Obtener ruta de la base de datos original
      final database = await DBHelper.database;
      final databasesPath = await getDatabasesPath();
      final dbPath = path.join(databasesPath, 'adopta_amigo.db');

      // 4. Copiar archivo de base de datos
      final dbFile = File(dbPath);
      if (!await dbFile.exists()) {
        return BackupResult(
          success: false,
          message: 'No se encontró la base de datos',
        );
      }

      // Leer bytes originales
      final dbBytes = await dbFile.readAsBytes();
      // Cifrar bytes
      final encryptedBytes = await AESEncryptionService.encryptBytes(dbBytes);
      // Guardar archivo cifrado
      final backupFile = File(backupPath);
      await backupFile.writeAsBytes(encryptedBytes);

      // 5. Calcular hash del backup para INTEGRIDAD
      final backupHash = sha256.convert(encryptedBytes).toString();
      final backupHMAC = IntegrityService.generateHMAC(
        base64Encode(encryptedBytes),
      );

      // 6. Obtener estadísticas de la base de datos
      final stats = await _getDatabaseStats(database);

      // 7. Crear metadata del backup
      final metadata = BackupMetadata(
        backupId: backupName,
        createdAt: DateTime.now(),
        userId: userId,
        description: description ?? 'Backup manual',
        fileSize: encryptedBytes.length,
        sha256Hash: backupHash,
        hmacSignature: backupHMAC,
        databaseVersion: await database.getVersion(),
        recordCounts: stats,
      );

      // 8. Guardar metadata
      final metadataFile = File(metadataPath);
      await metadataFile.writeAsString(jsonEncode(metadata.toJson()));

      // 9. Limpiar backups antiguos (mantener solo últimos N)
      await _cleanOldBackups();

      return BackupResult(
        success: true,
        message: 'Backup creado exitosamente',
        backupPath: backupPath,
        backupMetadata: metadata,
      );
    } catch (e) {
      return BackupResult(success: false, message: 'Error al crear backup: $e');
    }
  }

  /// Restaura la base de datos desde un backup
  ///
  /// DISPONIBILIDAD: Recuperación rápida ante fallos
  /// INTEGRIDAD: Verifica HMAC antes de restaurar
  static Future<RestoreResult> restoreBackup({
    required String backupId,
    required String userId,
  }) async {
    try {
      // --- OWASP A04:2021 Control de Acceso (RBAC) ---
      final int? userIdInt = int.tryParse(userId);
      if (userIdInt == null) {
        return RestoreResult(
          success: false,
          message: 'ID de usuario inválido para control de acceso',
        );
      }
      final rol = await DBHelper.obtenerRol(userIdInt);
      if (rol != 'admin' && rol != 'albergue') {
        return RestoreResult(
          success: false,
          message: 'No autorizado para restaurar backups',
        );
      }

      // 1. Obtener rutas del backup
      final backupDir = await _getBackupDirectory();
      final backupPath = path.join(
        backupDir.path,
        '$backupId$_backupExtension',
      );
      final metadataPath = path.join(
        backupDir.path,
        '$backupId$_metadataExtension',
      );

      // 2. Verificar que existan los archivos
      final backupFile = File(backupPath);
      final metadataFile = File(metadataPath);

      if (!await backupFile.exists() || !await metadataFile.exists()) {
        return RestoreResult(success: false, message: 'Backup no encontrado');
      }

      // 3. Leer y validar metadata
      final metadataJson = jsonDecode(await metadataFile.readAsString());
      final metadata = BackupMetadata.fromJson(metadataJson);

      // 4. Verificar INTEGRIDAD del backup
      final encryptedBytes = await backupFile.readAsBytes();
      final currentHash = sha256.convert(encryptedBytes).toString();
      final currentHMAC = IntegrityService.generateHMAC(
        base64Encode(encryptedBytes),
      );

      if (currentHash != metadata.sha256Hash) {
        return RestoreResult(
          success: false,
          message: 'Verificación de integridad falló: Hash no coincide',
        );
      }

      if (currentHMAC != metadata.hmacSignature) {
        return RestoreResult(
          success: false,
          message: 'Verificación de integridad falló: HMAC no coincide',
        );
      }

      // 5. Crear backup de seguridad de la BD actual antes de restaurar
      await createBackup(
        userId: userId,
        description: 'Backup automático antes de restauración',
      );

      // 6. Cerrar la base de datos actual
      final database = await DBHelper.database;
      final databasesPath = await getDatabasesPath();
      final dbPath = path.join(databasesPath, 'adopta_amigo.db');
      await database.close();

      // 7. Descifrar y restaurar el backup
      final decryptedBytes = await AESEncryptionService.decryptBytes(
        encryptedBytes,
      );
      final dbFile = File(dbPath);
      await dbFile.writeAsBytes(decryptedBytes);

      // 8. Reabrir la base de datos (resetear la instancia)
      DBHelper.resetDatabase();
      await DBHelper.database;

      return RestoreResult(
        success: true,
        message: 'Base de datos restaurada exitosamente',
        restoredMetadata: metadata,
      );
    } catch (e) {
      return RestoreResult(
        success: false,
        message: 'Error al restaurar backup: $e',
      );
    }
  }

  /// Lista todos los backups disponibles
  static Future<List<BackupMetadata>> listBackups() async {
    try {
      final backupDir = await _getBackupDirectory();
      final backups = <BackupMetadata>[];

      // Buscar todos los archivos .meta.json
      final files = backupDir.listSync();
      for (final file in files) {
        if (file is File && file.path.endsWith(_metadataExtension)) {
          try {
            final metadataJson = jsonDecode(await file.readAsString());
            final metadata = BackupMetadata.fromJson(metadataJson);
            backups.add(metadata);
          } catch (e) {
            // Ignorar archivos metadata corruptos
            continue;
          }
        }
      }

      // Ordenar por fecha (más reciente primero)
      backups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return backups;
    } catch (e) {
      return [];
    }
  }

  /// Elimina un backup específico
  static Future<bool> deleteBackup(String backupId) async {
    try {
      final backupDir = await _getBackupDirectory();
      final backupPath = path.join(
        backupDir.path,
        '$backupId$_backupExtension',
      );
      final metadataPath = path.join(
        backupDir.path,
        '$backupId$_metadataExtension',
      );

      final backupFile = File(backupPath);
      final metadataFile = File(metadataPath);

      if (await backupFile.exists()) {
        await backupFile.delete();
      }
      if (await metadataFile.exists()) {
        await metadataFile.delete();
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Verifica y crea backup automático si han pasado 24 horas
  ///
  /// DISPONIBILIDAD: Backups regulares sin intervención del usuario
  /// Se ejecuta al iniciar la aplicación
  static Future<BackupResult?> checkAndCreateDailyBackup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastBackupString = prefs.getString(_lastBackupKey);

      // Si nunca se ha creado un backup automático, crear uno ahora
      if (lastBackupString == null) {
        final result = await createAutomaticBackup();
        if (result.success) {
          await prefs.setString(
            _lastBackupKey,
            DateTime.now().toIso8601String(),
          );
        }
        return result;
      }

      // Verificar si han pasado 24 horas desde el último backup
      final lastBackup = DateTime.parse(lastBackupString);
      final now = DateTime.now();
      final hoursSinceLastBackup = now.difference(lastBackup).inHours;

      if (hoursSinceLastBackup >= _backupIntervalHours) {
        final result = await createAutomaticBackup();
        if (result.success) {
          await prefs.setString(_lastBackupKey, now.toIso8601String());
        }
        return result;
      }

      // No es necesario crear backup todavía
      return null;
    } catch (e) {
      return BackupResult(
        success: false,
        message: 'Error al verificar backup automático: $e',
      );
    }
  }

  /// Crea un backup automático programado
  ///
  /// DISPONIBILIDAD: Backups regulares sin intervención del usuario
  static Future<BackupResult> createAutomaticBackup() async {
    final now = DateTime.now();
    final formattedDate =
        '${now.day.toString().padLeft(2, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.year}';

    return createBackup(
      userId: 'SYSTEM_AUTO',
      description: 'Backup automático diario - $formattedDate',
    );
  }

  /// Obtiene la fecha del último backup automático
  static Future<DateTime?> getLastAutomaticBackupDate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastBackupString = prefs.getString(_lastBackupKey);
      if (lastBackupString != null) {
        return DateTime.parse(lastBackupString);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Obtiene las horas restantes hasta el próximo backup automático
  static Future<int?> getHoursUntilNextBackup() async {
    final lastBackup = await getLastAutomaticBackupDate();
    if (lastBackup == null) return 0; // Crear inmediatamente

    final now = DateTime.now();
    final hoursSinceLast = now.difference(lastBackup).inHours;
    final hoursRemaining = _backupIntervalHours - hoursSinceLast;

    return hoursRemaining > 0 ? hoursRemaining : 0;
  }

  /// Limpia backups antiguos, manteniendo solo los últimos N
  static Future<void> _cleanOldBackups() async {
    try {
      final backups = await listBackups();

      // Si hay más backups del límite, eliminar los más antiguos
      if (backups.length > _maxBackups) {
        final backupsToDelete = backups.skip(_maxBackups).toList();
        for (final backup in backupsToDelete) {
          await deleteBackup(backup.backupId);
        }
      }
    } catch (e) {
      // Ignorar errores de limpieza
    }
  }

  /// Obtiene el directorio de backups, creándolo si no existe
  static Future<Directory> _getBackupDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(path.join(appDir.path, _backupDirName));

    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }

    return backupDir;
  }

  /// Obtiene estadísticas de la base de datos
  static Future<Map<String, int>> _getDatabaseStats(Database db) async {
    final stats = <String, int>{};

    try {
      // --- OWASP A03:2021 SQL Injection ---
      // Todas las consultas usan parámetros preparados en DBHelper y aquí solo se usan queries de conteo sin interpolación.
      // Ejemplo seguro:
      // await db.query('albergues', where: 'usuario = ?', whereArgs: [usuario]);
      // ---
      // Contar albergues
      final alberguesResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM albergues',
      );
      stats['albergues'] = Sqflite.firstIntValue(alberguesResult) ?? 0;

      // Contar mascotas
      final mascotasResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM mascotas',
      );
      stats['mascotas'] = Sqflite.firstIntValue(mascotasResult) ?? 0;

      // Contar logs de auditoría
      final logsResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM audit_logs',
      );
      stats['audit_logs'] = Sqflite.firstIntValue(logsResult) ?? 0;
    } catch (e) {
      // Si falla, devolver stats vacíos
    }

    return stats;
  }

  /// Verifica la integridad de un backup sin restaurarlo
  static Future<bool> verifyBackupIntegrity(String backupId) async {
    try {
      final backupDir = await _getBackupDirectory();
      final backupPath = path.join(
        backupDir.path,
        '$backupId$_backupExtension',
      );
      final metadataPath = path.join(
        backupDir.path,
        '$backupId$_metadataExtension',
      );

      final backupFile = File(backupPath);
      final metadataFile = File(metadataPath);

      if (!await backupFile.exists() || !await metadataFile.exists()) {
        return false;
      }

      final metadataJson = jsonDecode(await metadataFile.readAsString());
      final metadata = BackupMetadata.fromJson(metadataJson);

      final backupBytes = await backupFile.readAsBytes();
      final currentHash = sha256.convert(backupBytes).toString();
      final currentHMAC = IntegrityService.generateHMAC(
        base64Encode(backupBytes),
      );

      return currentHash == metadata.sha256Hash &&
          currentHMAC == metadata.hmacSignature;
    } catch (e) {
      return false;
    }
  }

  /// Obtiene el tamaño total de todos los backups
  static Future<int> getTotalBackupSize() async {
    try {
      final backupDir = await _getBackupDirectory();
      int totalSize = 0;

      final files = backupDir.listSync();
      for (final file in files) {
        if (file is File) {
          totalSize += await file.length();
        }
      }

      return totalSize;
    } catch (e) {
      return 0;
    }
  }
}

/// Metadata de un backup
class BackupMetadata {
  final String backupId;
  final DateTime createdAt;
  final String userId;
  final String description;
  final int fileSize;
  final String sha256Hash;
  final String hmacSignature;
  final int databaseVersion;
  final Map<String, int> recordCounts;

  BackupMetadata({
    required this.backupId,
    required this.createdAt,
    required this.userId,
    required this.description,
    required this.fileSize,
    required this.sha256Hash,
    required this.hmacSignature,
    required this.databaseVersion,
    required this.recordCounts,
  });

  Map<String, dynamic> toJson() {
    return {
      'backup_id': backupId,
      'created_at': createdAt.toIso8601String(),
      'user_id': userId,
      'description': description,
      'file_size': fileSize,
      'sha256_hash': sha256Hash,
      'hmac_signature': hmacSignature,
      'database_version': databaseVersion,
      'record_counts': recordCounts,
    };
  }

  factory BackupMetadata.fromJson(Map<String, dynamic> json) {
    return BackupMetadata(
      backupId: json['backup_id'],
      createdAt: DateTime.parse(json['created_at']),
      userId: json['user_id'],
      description: json['description'],
      fileSize: json['file_size'],
      sha256Hash: json['sha256_hash'],
      hmacSignature: json['hmac_signature'],
      databaseVersion: json['database_version'],
      recordCounts: Map<String, int>.from(json['record_counts']),
    );
  }

  String get formattedSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024)
      return '${(fileSize / 1024).toStringAsFixed(2)} KB';
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String get formattedDate {
    return '${createdAt.day}/${createdAt.month}/${createdAt.year} ${createdAt.hour}:${createdAt.minute.toString().padLeft(2, '0')}';
  }
}

/// Resultado de operación de backup
class BackupResult {
  final bool success;
  final String message;
  final String? backupPath;
  final BackupMetadata? backupMetadata;

  BackupResult({
    required this.success,
    required this.message,
    this.backupPath,
    this.backupMetadata,
  });
}

/// Resultado de operación de restauración
class RestoreResult {
  final bool success;
  final String message;
  final BackupMetadata? restoredMetadata;

  RestoreResult({
    required this.success,
    required this.message,
    this.restoredMetadata,
  });
}
