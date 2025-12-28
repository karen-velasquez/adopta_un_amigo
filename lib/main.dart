import 'package:adopta_un_amigo/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:adopta_un_amigo/database/db_helper.dart';
import 'package:adopta_un_amigo/models/albergue.dart';
import 'package:adopta_un_amigo/services/encryption_service.dart';
import 'package:adopta_un_amigo/services/backup_service.dart';

/// Punto de entrada de la aplicación "Adopta un Amigo"
///
/// Sistema con seguridad implementada:
/// - Tríada CIA (Confidencialidad, Integridad, Disponibilidad)
/// - Autenticación MFA con Google Authenticator
/// - Rate limiting contra ataques de fuerza bruta
/// - Backups automáticos diarios
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ⚠️ SOLO PARA DESARROLLO/TESTING ⚠️
  // Comentar o remover en producción
  await _insertarDatosDemo();

  // DISPONIBILIDAD: Crear backup automático diario si es necesario
  await _verificarBackupAutomatico();

  // SEGURIDAD: Verificar y dar de baja adoptantes inactivos (>12 meses)
  await _verificarAdoptantesInactivos();

  runApp(const ProviderScope(child: MyApp()));
}

/// Verifica y crea backup automático diario
///
/// DISPONIBILIDAD (Tríada CIA):
/// - Ejecuta cada vez que se inicia la app
/// - Crea backup si han pasado 24 horas desde el último
/// - Limita automáticamente a 10 backups (elimina los más antiguos)
Future<void> _verificarBackupAutomatico() async {
  try {
    final result = await BackupService.checkAndCreateDailyBackup();

    if (result != null) {
      if (result.success) {
        debugPrint(
          '✅ Backup automático creado: ${result.backupMetadata?.description}',
        );
        debugPrint('   Tamaño: ${result.backupMetadata?.formattedSize}');
      } else {
        debugPrint('⚠️  Error al crear backup automático: ${result.message}');
      }
    } else {
      final hoursUntilNext = await BackupService.getHoursUntilNextBackup();
      debugPrint('⏰ Próximo backup automático en: $hoursUntilNext horas');
    }
  } catch (e) {
    debugPrint('⚠️  Error al verificar backup automático: $e');
  }
}

/// Verifica y da de baja adoptantes inactivos (>12 meses sin acceso)
///
/// SEGURIDAD Y CUMPLIMIENTO:
/// - Ejecuta cada vez que se inicia la app
/// - Elimina adoptantes que no han accedido en 12 meses
/// - Guarda registro en tabla de inactivos antes de eliminar
/// - Registra la acción en audit logs
Future<void> _verificarAdoptantesInactivos() async {
  try {
    await DBHelper.verificarYDarDeBajaInactivos();
  } catch (e) {
    debugPrint('⚠️  Error al verificar adoptantes inactivos: $e');
  }
}

/// ⚠️ DATOS DEMO - SOLO PARA DESARROLLO ⚠️
///
/// IMPORTANTE: Esta función crea cuentas de prueba con contraseñas conocidas.
/// DEBE SER REMOVIDA O DESHABILITADA EN PRODUCCIÓN.
///
/// Las contraseñas demo cumplen con los requisitos de seguridad pero son públicas.
Future<void> _insertarDatosDemo() async {
  // Verificar si ya existe un albergue (evita duplicados)
  final existe = await DBHelper.existeUsuario("demo_esperanza");
  if (existe) return; // Ya se crearon cuentas demo

  // Contraseña demo segura (cumple requisitos de validación)
  // ⚠️ ESTO ES CONOCIDO PÚBLICAMENTE - SOLO PARA TESTING
  const passwordDemo =
      "Demo2025!Secure"; // Cumple: 12+ chars, mayúscula, minúscula, número, especial

  // Crear albergues demo con seguridad implementada
  final alberguesDemo = [
    {
      'nombre': 'Refugio Esperanza',
      'usuario': 'demo_esperanza',
      'contacto': '9990001',
    },
    {
      'nombre': 'Albergue Patitas Felices',
      'usuario': 'demo_patitas',
      'contacto': '9990002',
    },
  ];

  for (final data in alberguesDemo) {
    // Generar salt y hash (CONFIDENCIALIDAD)
    final salt = EncryptionService.generateSalt();
    final hashedPassword = EncryptionService.hashPassword(passwordDemo, salt);

    final albergue = Albergue(
      nombre: data['nombre']!,
      usuario: data['usuario']!,
      password: hashedPassword, // Hash, NO texto plano
      contacto: data['contacto']!,
      passwordSalt: salt,
      lastPasswordChange: DateTime.now(),
      createdAt: DateTime.now(),
      mfaEnabled: false, // MFA deshabilitado para cuentas demo
      failedLoginAttempts: 0,
    );

    await DBHelper.insertarAlbergue(albergue);
  }

  // Mensaje en consola para desarrolladores
  debugPrint('═══════════════════════════════════════════════════');
  debugPrint('⚠️  CUENTAS DEMO CREADAS - SOLO DESARROLLO  ⚠️');
  debugPrint('═══════════════════════════════════════════════════');
  debugPrint('Usuario: demo_esperanza');
  debugPrint('Usuario: demo_patitas');
  debugPrint('Contraseña (ambas): Demo2025!Secure');
  debugPrint('');
  debugPrint('🔐 Seguridad implementada:');
  debugPrint('  ✓ Contraseñas hasheadas con PBKDF2 + salt');
  debugPrint('  ✓ Validación de fortaleza de contraseñas');
  debugPrint('  ✓ Rate limiting contra fuerza bruta');
  debugPrint('  ✓ Autenticación MFA con Supabase (sin apps externas)');
  debugPrint('  ✓ Logging de auditoría');
  debugPrint('');
  debugPrint('⚠️  REMOVER ESTA FUNCIÓN EN PRODUCCIÓN  ⚠️');
  debugPrint('═══════════════════════════════════════════════════');
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Adopta un Amigo',
      theme: ThemeData(primarySwatch: Colors.teal),
      home: LoginScreen(),
    );
  }
}
