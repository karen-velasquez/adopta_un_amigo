import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/albergue.dart';
import '../models/mascota.dart';
import '../services/encryption_service.dart';

/// Database Helper con Seguridad Implementada
///
/// Tríada CIA:
/// - CONFIDENCIALIDAD: Passwords hasheados con PBKDF2 + salt
/// - INTEGRIDAD: Campos de auditoría y logging
/// - DISPONIBILIDAD: Rate limiting y control de acceso
class DBHelper {
  /// Inserta los roles base si no existen
  static Future<void> insertarRolesBase() async {
    final db = await database;
    final roles = [
      {'nombre': 'albergue', 'descripcion': 'Usuario de albergue'},
      {'nombre': 'adoptante', 'descripcion': 'Usuario adoptante'},
    ];
    for (final rol in roles) {
      final existe = await db.query(
        'roles',
        where: 'nombre = ?',
        whereArgs: [rol['nombre']],
      );
      if (existe.isEmpty) {
        await db.insert('roles', rol);
      }
    }
  }

  /// Asigna un rol a un usuario (albergue_id)
  static Future<void> asignarRol(int albergueId, String nombreRol) async {
    final db = await database;
    final rol = await db.query(
      'roles',
      where: 'nombre = ?',
      whereArgs: [nombreRol],
    );
    if (rol.isEmpty) throw Exception('Rol no existe');
    final rolId = rol.first['id'] as int;
    // Eliminar roles previos
    await db.delete(
      'user_roles',
      where: 'albergue_id = ?',
      whereArgs: [albergueId],
    );
    // Insertar nuevo rol
    await db.insert('user_roles', {'albergue_id': albergueId, 'rol_id': rolId});
  }

  /// Obtiene el nombre del rol de un usuario
  static Future<String?> obtenerRol(int albergueId) async {
    final db = await database;
    final res = await db.rawQuery(
      '''
        SELECT r.nombre FROM roles r
        JOIN user_roles ur ON ur.rol_id = r.id
        WHERE ur.albergue_id = ?
        LIMIT 1
      ''',
      [albergueId],
    );
    if (res.isNotEmpty) return res.first['nombre'] as String;
    return null;
  }

  /// Guarda un hash de contraseña en el historial
  static Future<void> guardarPasswordEnHistorial(
    int albergueId,
    String passwordHash,
  ) async {
    final db = await database;
    await db.insert('password_history', {
      'albergue_id': albergueId,
      'password_hash': passwordHash,
      'changed_at': DateTime.now().toIso8601String(),
    });
  }

  /// Obtiene los últimos N hashes de contraseña para un usuario
  static Future<List<String>> obtenerUltimosHashes(
    int albergueId, {
    int cantidad = 3,
  }) async {
    final db = await database;
    final res = await db.query(
      'password_history',
      where: 'albergue_id = ?',
      whereArgs: [albergueId],
      orderBy: 'changed_at DESC',
      limit: cantidad,
    );
    return res.map((e) => e['password_hash'] as String).toList();
  }

  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await initDB();
    return _db!;
  }

  /// Resetea la instancia de la base de datos (para restauración de backups)
  static void resetDatabase() {
    _db = null;
  }

  static Future<Database> initDB() async {
    final path = join(await getDatabasesPath(), 'adopta_amigo.db');
    return await openDatabase(
      path,
      version: 4, // INCREMENTADO para agregar tabla access_logs y baja automática
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  /// Crea las tablas con campos de seguridad desde el inicio
  static Future<void> _createDB(Database db, int version) async {
    // Crear tabla albergues con campos de seguridad
    await db.execute('''
      CREATE TABLE albergues (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        usuario TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        contacto TEXT NOT NULL,

        -- Campos de seguridad - CONFIDENCIALIDAD
        password_salt TEXT NOT NULL,
        last_password_change TEXT,

        -- Campos MFA
        mfa_enabled INTEGER DEFAULT 0,
        mfa_enabled_at TEXT,

        -- Campos de auditoría - INTEGRIDAD
        created_at TEXT NOT NULL,
        last_login TEXT,
        failed_login_attempts INTEGER DEFAULT 0,
        account_locked_until TEXT
      );
    ''');

    // Crear tabla adoptantes
    await db.execute('''
      CREATE TABLE adoptantes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        usuario TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        contacto TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        last_password_change TEXT,
        created_at TEXT NOT NULL,
        last_login TEXT,
        failed_login_attempts INTEGER DEFAULT 0,
        account_locked_until TEXT
      );
    ''');

    // Crear tabla de roles
    await db.execute('''
      CREATE TABLE roles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT UNIQUE NOT NULL,
        descripcion TEXT
      );
    ''');

    // Crear tabla de asignación usuario-rol
    await db.execute('''
      CREATE TABLE user_roles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        albergue_id INTEGER NOT NULL,
        rol_id INTEGER NOT NULL,
        FOREIGN KEY (albergue_id) REFERENCES albergues(id) ON DELETE CASCADE,
        FOREIGN KEY (rol_id) REFERENCES roles(id) ON DELETE CASCADE
      );
    ''');

    // Tabla de historial de contraseñas
    await db.execute('''
      CREATE TABLE password_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        albergue_id INTEGER NOT NULL,
        password_hash TEXT NOT NULL,
        changed_at TEXT NOT NULL,
        FOREIGN KEY (albergue_id) REFERENCES albergues(id) ON DELETE CASCADE
      );
    ''');

    // Crear tabla mascotas
    await db.execute('''
      CREATE TABLE mascotas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        albergue_id INTEGER NOT NULL,
        nombre TEXT NOT NULL,
        raza TEXT,
        genero TEXT,
        fecha_nacimiento TEXT,
        descripcion TEXT,
        estado TEXT,
        imagen_path TEXT,
        FOREIGN KEY (albergue_id) REFERENCES albergues(id) ON DELETE CASCADE
      );
    ''');

    // Crear tabla de logs de auditoría - INTEGRIDAD
    await db.execute('''
      CREATE TABLE audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        action TEXT NOT NULL,
        details TEXT,
        timestamp TEXT NOT NULL,
        ip_address TEXT,
        signature TEXT NOT NULL
      );
    ''');

    // Crear tabla de accesos - AUDITORÍA
    await db.execute('''
      CREATE TABLE access_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        user_type TEXT NOT NULL,
        login_timestamp TEXT NOT NULL,
        ip_address TEXT,
        device_info TEXT
      );
    ''');

    // Crear tabla de usuarios dados de baja
    await db.execute('''
      CREATE TABLE adoptantes_inactivos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        adoptante_id INTEGER NOT NULL,
        nombre TEXT NOT NULL,
        usuario TEXT NOT NULL,
        fecha_baja TEXT NOT NULL,
        razon TEXT NOT NULL,
        ultimo_acceso TEXT
      );
    ''');
  }

  /// Migra la base de datos de v1 a v2 con seguridad mejorada
  static Future<void> _upgradeDB(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      print('Migrando base de datos a versión 2 con seguridad mejorada...');

      // 1. Obtener todos los albergues existentes
      final albergues = await db.query('albergues');

      // 2. Crear tabla temporal con nueva estructura
      await db.execute('''
        CREATE TABLE albergues_new (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          nombre TEXT NOT NULL,
          usuario TEXT UNIQUE NOT NULL,
          password TEXT NOT NULL,
          contacto TEXT NOT NULL,
          password_salt TEXT NOT NULL,
          last_password_change TEXT,
          mfa_enabled INTEGER DEFAULT 0,
          mfa_enabled_at TEXT,
          created_at TEXT NOT NULL,
          last_login TEXT,
          failed_login_attempts INTEGER DEFAULT 0,
          account_locked_until TEXT
        );
      ''');

      // 3. Migrar datos con hasheo de contraseñas
      for (final albergue in albergues) {
        final plainPassword = albergue['password'] as String;
        final salt = EncryptionService.generateSalt();
        final hashedPassword = EncryptionService.hashPassword(
          plainPassword,
          salt,
        );

        await db.insert('albergues_new', {
          'id': albergue['id'],
          'nombre': albergue['nombre'],
          'usuario': albergue['usuario'],
          'password': hashedPassword, // HASHEADO
          'contacto': albergue['contacto'] ?? '',
          'password_salt': salt,
          'last_password_change': DateTime.now().toIso8601String(),
          'mfa_enabled': 0,
          'mfa_enabled_at': null,
          'created_at': DateTime.now().toIso8601String(),
          'last_login': null,
          'failed_login_attempts': 0,
          'account_locked_until': null,
        });
      }

      // 4. Eliminar tabla antigua y renombrar
      await db.execute('DROP TABLE albergues');
      await db.execute('ALTER TABLE albergues_new RENAME TO albergues');

      // 5. Crear tabla de audit logs
      await db.execute('''
        CREATE TABLE audit_logs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id TEXT NOT NULL,
          action TEXT NOT NULL,
          details TEXT,
          timestamp TEXT NOT NULL,
          ip_address TEXT,
          signature TEXT NOT NULL
        );
      ''');

      print('✓ Migración completada: Contraseñas hasheadas con PBKDF2');
      print('✓ MFA habilitado para nuevos usuarios');
      print('✓ Sistema de auditoría implementado');
    }

    // Migración de v2 a v3: Agregar tabla password_history
    if (oldVersion < 3) {
      print('Migrando base de datos a versión 3: Agregando historial de contraseñas...');

      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS password_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            albergue_id INTEGER NOT NULL,
            password_hash TEXT NOT NULL,
            changed_at TEXT NOT NULL,
            FOREIGN KEY (albergue_id) REFERENCES albergues(id) ON DELETE CASCADE
          );
        ''');

        // Crear tabla de roles si no existe
        await db.execute('''
          CREATE TABLE IF NOT EXISTS roles (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT UNIQUE NOT NULL,
            descripcion TEXT
          );
        ''');

        // Crear tabla de user_roles si no existe
        await db.execute('''
          CREATE TABLE IF NOT EXISTS user_roles (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            albergue_id INTEGER NOT NULL,
            rol_id INTEGER NOT NULL,
            FOREIGN KEY (albergue_id) REFERENCES albergues(id) ON DELETE CASCADE,
            FOREIGN KEY (rol_id) REFERENCES roles(id) ON DELETE CASCADE
          );
        ''');

        print('✓ Migración v3 completada: Historial de contraseñas y roles');
      } catch (e) {
        print('Error en migración v3: $e');
      }
    }

    // Migración de v3 a v4: Agregar tabla access_logs y adoptantes_inactivos
    if (oldVersion < 4) {
      print('Migrando base de datos a versión 4: Agregando auditoría de accesos...');

      try {
        // Crear tabla adoptantes si no existe
        await db.execute('''
          CREATE TABLE IF NOT EXISTS adoptantes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            usuario TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL,
            contacto TEXT NOT NULL,
            password_salt TEXT NOT NULL,
            last_password_change TEXT,
            created_at TEXT NOT NULL,
            last_login TEXT,
            failed_login_attempts INTEGER DEFAULT 0,
            account_locked_until TEXT
          );
        ''');

        // Crear tabla de accesos
        await db.execute('''
          CREATE TABLE IF NOT EXISTS access_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            user_type TEXT NOT NULL,
            login_timestamp TEXT NOT NULL,
            ip_address TEXT,
            device_info TEXT
          );
        ''');

        // Crear tabla de adoptantes dados de baja
        await db.execute('''
          CREATE TABLE IF NOT EXISTS adoptantes_inactivos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            adoptante_id INTEGER NOT NULL,
            nombre TEXT NOT NULL,
            usuario TEXT NOT NULL,
            fecha_baja TEXT NOT NULL,
            razon TEXT NOT NULL,
            ultimo_acceso TEXT
          );
        ''');

        print('✓ Migración v4 completada: Auditoría de accesos y baja automática');
      } catch (e) {
        print('Error en migración v4: $e');
      }
    }
  }

  // ==============================
  // CRUD para Albergues - CON SEGURIDAD
  // ==============================

  /// Insertar albergue - CONFIDENCIALIDAD: Password hasheado
  static Future<int> insertarAlbergue(Albergue a) async {
    final db = await database;
    try {
      return await db.insert('albergues', a.toMap());
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        // No usar print en producción, se mantiene solo para debug
        return -1;
      } else {
        rethrow;
      }
    }
  }

  /// Actualizar albergue
  static Future<int> actualizarAlbergue(Albergue a) async {
    final db = await database;
    return await db.update(
      'albergues',
      a.toMap(),
      where: 'id = ?',
      whereArgs: [a.id],
    );
  }

  /// Verifica si un usuario ya existe
  static Future<bool> existeUsuario(String usuario) async {
    final db = await database;
    final res = await db.query(
      'albergues',
      where: 'usuario = ?',
      whereArgs: [usuario],
    );
    return res.isNotEmpty;
  }

  /// Login con contraseña hasheada - CONFIDENCIALIDAD
  ///
  /// Verifica el hash de la contraseña en lugar de comparación directa
  static Future<Albergue?> loginAlbergue(
    String usuario,
    String password,
  ) async {
    final db = await database;

    // 1. Buscar usuario
    final result = await db.query(
      'albergues',
      where: 'usuario = ?',
      whereArgs: [usuario],
    );

    if (result.isEmpty) return null;

    // 2. Verificar contraseña con hash
    final albergue = Albergue.fromMap(result.first);
    final isPasswordValid = EncryptionService.verifyPassword(
      password,
      albergue.password,
      albergue.passwordSalt,
    );

    if (!isPasswordValid) return null;

    // 3. Verificar si la cuenta está bloqueada - DISPONIBILIDAD
    if (albergue.isLocked) {
      return null; // Cuenta bloqueada
    }

    return albergue;
  }

  /// Obtener albergue por ID
  static Future<Albergue?> obtenerAlberguePorId(int id) async {
    final db = await database;
    final result = await db.query(
      'albergues',
      where: 'id = ?',
      whereArgs: [id],
    );

    if (result.isNotEmpty) {
      return Albergue.fromMap(result.first);
    }
    return null;
  }

  /// Actualizar último login - INTEGRIDAD (auditoría)
  static Future<void> actualizarUltimoLogin(int albergueId) async {
    final db = await database;
    await db.update(
      'albergues',
      {
        'last_login': DateTime.now().toIso8601String(),
        'failed_login_attempts': 0, // Reset en login exitoso
      },
      where: 'id = ?',
      whereArgs: [albergueId],
    );

    // Registrar acceso en access_logs
    await registrarAcceso(albergueId, 'albergue');
  }

  /// Actualizar último login de adoptante
  static Future<void> actualizarUltimoLoginAdoptante(int adoptanteId) async {
    final db = await database;
    await db.update(
      'adoptantes',
      {
        'last_login': DateTime.now().toIso8601String(),
        'failed_login_attempts': 0,
      },
      where: 'id = ?',
      whereArgs: [adoptanteId],
    );

    // Registrar acceso en access_logs
    await registrarAcceso(adoptanteId, 'adoptante');
  }

  /// Incrementar intentos fallidos - DISPONIBILIDAD (rate limiting)
  static Future<void> incrementarIntentosFallidos(String usuario) async {
    final db = await database;
    await db.rawUpdate(
      '''
      UPDATE albergues
      SET failed_login_attempts = failed_login_attempts + 1
      WHERE usuario = ?
    ''',
      [usuario],
    );
  }

  /// Bloquear cuenta temporalmente - DISPONIBILIDAD
  static Future<void> bloquearCuenta(String usuario, DateTime hasta) async {
    final db = await database;
    await db.update(
      'albergues',
      {'account_locked_until': hasta.toIso8601String()},
      where: 'usuario = ?',
      whereArgs: [usuario],
    );
  }

  // ==============================
  // Audit Logs - INTEGRIDAD
  // ==============================

  /// Guardar log de auditoría
  static Future<int> insertarAuditLog(Map<String, dynamic> log) async {
    final db = await database;
    return await db.insert('audit_logs', log);
  }

  /// Obtener logs de auditoría
  static Future<List<Map<String, dynamic>>> obtenerAuditLogs({
    String? userId,
    int? limit,
  }) async {
    final db = await database;
    String query = 'SELECT * FROM audit_logs';
    List<dynamic> args = [];

    if (userId != null) {
      query += ' WHERE user_id = ?';
      args.add(userId);
    }

    query += ' ORDER BY timestamp DESC';

    if (limit != null) {
      query += ' LIMIT ?';
      args.add(limit);
    }

    return await db.rawQuery(query, args);
  }

  // ==============================
  // CRUD para Mascotas
  // ==============================

  static Future<int> insertarMascota(Mascota m) async {
    final db = await database;
    return await db.insert('mascotas', m.toMap());
  }

  static Future<List<Mascota>> obtenerMascotasPorAlbergue(
    int albergueId,
  ) async {
    final db = await database;
    final result = await db.query(
      'mascotas',
      where: 'albergue_id = ?',
      whereArgs: [albergueId],
    );

    return result.map((e) => Mascota.fromMap(e)).toList();
  }

  static Future<List<Mascota>> obtenerTodasLasMascotas() async {
    final db = await database;
    final result = await db.query('mascotas');
    return result.map((e) => Mascota.fromMap(e)).toList();
  }

  static Future<int> actualizarMascota(Mascota m) async {
    final db = await database;
    return await db.update(
      'mascotas',
      m.toMap(),
      where: 'id = ?',
      whereArgs: [m.id],
    );
  }

  static Future<int> eliminarMascota(int id) async {
    final db = await database;
    return await db.delete('mascotas', where: 'id = ?', whereArgs: [id]);
  }

  // ==============================
  // AUDITORÍA DE ACCESOS
  // ==============================

  /// Registrar acceso de usuario (albergue o adoptante)
  static Future<void> registrarAcceso(int userId, String userType) async {
    final db = await database;
    await db.insert('access_logs', {
      'user_id': userId,
      'user_type': userType,
      'login_timestamp': DateTime.now().toIso8601String(),
      'ip_address': null, // Se puede obtener si hay conectividad de red
      'device_info': null, // Se puede obtener info del dispositivo si se requiere
    });
  }

  /// Obtener historial de accesos de un usuario
  static Future<List<Map<String, dynamic>>> obtenerHistorialAccesos(
    int userId,
    String userType, {
    int? limit,
  }) async {
    final db = await database;
    return await db.query(
      'access_logs',
      where: 'user_id = ? AND user_type = ?',
      whereArgs: [userId, userType],
      orderBy: 'login_timestamp DESC',
      limit: limit,
    );
  }

  /// Obtener último acceso de un usuario
  static Future<DateTime?> obtenerUltimoAcceso(
    int userId,
    String userType,
  ) async {
    final db = await database;
    final result = await db.query(
      'access_logs',
      where: 'user_id = ? AND user_type = ?',
      whereArgs: [userId, userType],
      orderBy: 'login_timestamp DESC',
      limit: 1,
    );

    if (result.isNotEmpty) {
      final timestamp = result.first['login_timestamp'] as String;
      return DateTime.parse(timestamp);
    }
    return null;
  }

  // ==============================
  // BAJA AUTOMÁTICA DE ADOPTANTES INACTIVOS
  // ==============================

  /// Dar de baja adoptantes inactivos (más de 12 meses sin acceder)
  static Future<int> darDeBajaAdoptantesInactivos() async {
    final db = await database;
    final fechaLimite = DateTime.now().subtract(const Duration(days: 365));

    // Obtener adoptantes que no han ingresado en los últimos 12 meses
    final adoptantesInactivos = await db.rawQuery(
      '''
      SELECT a.* FROM adoptantes a
      WHERE a.last_login IS NULL
         OR a.last_login < ?
      ''',
      [fechaLimite.toIso8601String()],
    );

    int bajas = 0;

    for (final adoptante in adoptantesInactivos) {
      // Guardar registro en tabla de inactivos
      await db.insert('adoptantes_inactivos', {
        'adoptante_id': adoptante['id'],
        'nombre': adoptante['nombre'],
        'usuario': adoptante['usuario'],
        'fecha_baja': DateTime.now().toIso8601String(),
        'razon': 'Inactividad por más de 12 meses',
        'ultimo_acceso': adoptante['last_login'],
      });

      // Eliminar adoptante
      await db.delete(
        'adoptantes',
        where: 'id = ?',
        whereArgs: [adoptante['id']],
      );

      bajas++;
    }

    return bajas;
  }

  /// Verificar y dar de baja adoptantes inactivos automáticamente
  /// Se debe llamar periódicamente (por ejemplo, al iniciar la app)
  static Future<void> verificarYDarDeBajaInactivos() async {
    try {
      final bajas = await darDeBajaAdoptantesInactivos();
      if (bajas > 0) {
        // Registrar en audit logs
        await insertarAuditLog({
          'user_id': 'SYSTEM',
          'action': 'BAJA_AUTOMATICA_ADOPTANTES',
          'details': 'Se dieron de baja $bajas adoptante(s) por inactividad',
          'timestamp': DateTime.now().toIso8601String(),
          'ip_address': null,
          'signature': EncryptionService.generateSalt(), // Firma del sistema
        });
      }
    } catch (e) {
      // Error silencioso - no afecta la experiencia del usuario
      return;
    }
  }

  /// Obtener lista de adoptantes dados de baja
  static Future<List<Map<String, dynamic>>> obtenerAdoptantesDadosDeBaja({
    int? limit,
  }) async {
    final db = await database;
    return await db.query(
      'adoptantes_inactivos',
      orderBy: 'fecha_baja DESC',
      limit: limit,
    );
  }

  /// Verificar si un adoptante está inactivo (más de 12 meses sin acceso)
  static Future<bool> esAdoptanteInactivo(int adoptanteId) async {
    final db = await database;
    final result = await db.query(
      'adoptantes',
      where: 'id = ?',
      whereArgs: [adoptanteId],
    );

    if (result.isEmpty) return false;

    final lastLogin = result.first['last_login'] as String?;
    if (lastLogin == null) {
      // Nunca ha ingresado - verificar fecha de creación
      final createdAt = result.first['created_at'] as String;
      final fechaCreacion = DateTime.parse(createdAt);
      final diferencia = DateTime.now().difference(fechaCreacion);
      return diferencia.inDays > 365;
    }

    final ultimoAcceso = DateTime.parse(lastLogin);
    final diferencia = DateTime.now().difference(ultimoAcceso);
    return diferencia.inDays > 365;
  }
}
