# Pasos para Revertir a Usuario + Google Authenticator (MFA Local)

## ✅ Ya Completado

1. **pubspec.yaml** - Ya revertido:
   - ✅ Eliminado: `supabase_flutter: ^2.5.0`
   - ✅ Agregado: `otp: ^3.1.4`, `qr_flutter: ^4.1.0`, `flutter_secure_storage: ^9.0.0`
   - **Ejecutar**: `flutter pub get`

2. **login_screen.dart** - Ya revertido:
   - ✅ `emailController` → `userController`
   - ✅ Campo "Correo Electrónico" → "Usuario"
   - ✅ Eliminada validación de formato email

## ⏳ Pendiente de Revertir

### 1. `lib/screens/registro_albergue_screen.dart`

Cambiar todas las referencias de `emailController` a `usuarioController`:

```dart
// Línea 28: Declaración
final usuarioController = TextEditingController();

// Línea 41: Inicialización en edición
usuarioController.text = widget.albergueParaEditar!.usuario;

// Línea 67: Dispose
usuarioController.dispose();

// Líneas 76, 87: ELIMINAR validación de email completa:
// REMOVER BLOQUE:
// if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(emailController.text.trim())) {
//   ...
// }

// Línea 148: Parámetro de registro
usuarioController.text.trim(), // Usuario, no email

// Líneas 162, 231, 284, 294, 331: Cambiar emailController → usuarioController

// Línea 376: TextField
_buildTextField(usuarioController, 'Usuario'), // NO keyboardType

// ELIMINAR imports de supabase_service.dart (línea 8)

// ELIMINAR bloque completo de Supabase signup (líneas ~160-180):
// try {
//   final supaUser = await SupabaseService.signUpOrSignIn(...);
// ...
// } catch (e) {}

// ELIMINAR lógica de email confirmed (líneas ~184-215)
```

### 2. `lib/services/mfa_service.dart`

Reemplazar TODO el archivo con código original usando `otp`:

```dart
import 'package:otp/otp.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:math';

class MFAService {
  static const _storage = FlutterSecureStorage();
  static const _secretKey = 'mfa_secret_';

  /// Genera un secreto aleatorio para TOTP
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
    return currentCode == code;
  }

  /// Genera URI para código QR (compatible con Google Authenticator)
  static String generateQRCodeURI(String secret, String accountName) {
    return 'otpauth://totp/AdoptaUnAmigo:$accountName?secret=$secret&issuer=AdoptaUnAmigo';
  }

  /// Elimina el secreto MFA
  static Future<void> deleteSecret(int userId) async {
    await _storage.delete(key: '$_secretKey$userId');
  }
}
```

### 3. `lib/screens/mfa_setup_screen.dart`

Reemplazar TODO el archivo:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/mfa_service.dart';
import '../models/albergue.dart';
import '../database/db_helper.dart';

class MFASetupScreen extends StatefulWidget {
  final Albergue albergue;

  const MFASetupScreen({super.key, required this.albergue});

  @override
  State<MFASetupScreen> createState() => _MFASetupScreenState();
}

class _MFASetupScreenState extends State<MFASetupScreen> {
  String? _mfaSecret;
  String? _qrCodeUri;
  final _verificationController = TextEditingController();
  bool _isVerifying = false;
  bool _setupCompleted = false;

  @override
  void initState() {
    super.initState();
    _initializeMFA();
  }

  void _initializeMFA() {
    final secret = MFAService.generateSecret();
    final uri = MFAService.generateQRCodeURI(secret, widget.albergue.usuario);

    setState(() {
      _mfaSecret = secret;
      _qrCodeUri = uri;
    });
  }

  Future<void> _verifyAndEnableMFA() async {
    setState(() {
      _isVerifying = true;
    });

    final code = _verificationController.text.trim();

    if (code.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El código debe tener 6 dígitos')),
      );
      setState(() {
        _isVerifying = false;
      });
      return;
    }

    final isValid = MFAService.verifyTOTP(_mfaSecret!, code);

    if (!isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Código incorrecto. Intenta de nuevo.'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() {
        _isVerifying = false;
      });
      return;
    }

    // Guardar secreto y actualizar albergue
    await MFAService.saveSecret(widget.albergue.id!, _mfaSecret!);

    final updatedAlbergue = widget.albergue.copyWith(
      mfaEnabled: true,
      mfaEnabledAt: DateTime.now(),
    );

    await DBHelper.actualizarAlbergue(updatedAlbergue);

    setState(() {
      _setupCompleted = true;
      _isVerifying = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✓ MFA activado exitosamente'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copiado al portapapeles')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_setupCompleted) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('MFA Activado'),
          backgroundColor: Colors.green,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle, size: 100, color: Colors.green),
              const SizedBox(height: 24),
              const Text(
                '¡MFA Activado Exitosamente!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continuar'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurar MFA'),
        backgroundColor: Colors.purple,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.security, size: 80, color: Colors.purple),
            const SizedBox(height: 16),
            const Text(
              'Autenticación de Dos Factores',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            
            // QR Code
            if (_qrCodeUri != null)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: QrImageView(
                    data: _qrCodeUri!,
                    version: QrVersions.auto,
                    size: 200.0,
                  ),
                ),
              ),
            const SizedBox(height: 24),

            // Código secreto
            if (_mfaSecret != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Text(
                        'Código secreto (para ingreso manual):',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _mfaSecret!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy),
                            onPressed: () => _copyToClipboard(_mfaSecret!),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 32),

            // Campo de verificación
            TextField(
              controller: _verificationController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                letterSpacing: 8,
                fontWeight: FontWeight.bold,
              ),
              decoration: const InputDecoration(
                hintText: '000000',
                labelText: 'Código de verificación',
                border: OutlineInputBorder(),
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 24),

            ElevatedButton(
              onPressed: _isVerifying ? null : _verifyAndEnableMFA,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isVerifying
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('Verificar y Activar MFA'),
            ),
          ],
        ),
      ),
    );
  }
}
```

### 4. `lib/screens/mfa_verification_screen.dart`

Actualizar método de verificación:

```dart
Future<void> _verificarMFA() async {
  setState(() {
    _isVerifying = true;
    _errorMessage = null;
  });

  final code = _codeController.text.trim();

  if (code.length != 6) {
    setState(() {
      _errorMessage = 'El código debe tener 6 dígitos';
      _isVerifying = false;
    });
    return;
  }

  // Obtener secreto almacenado
  final secret = await MFAService.getSecret(widget.albergue.id!);

  if (secret == null) {
    setState(() {
      _errorMessage = 'No se encontró configuración MFA';
      _isVerifying = false;
    });
    return;
  }

  // Verificar código
  final isValid = MFAService.verifyTOTP(secret, code);

  if (isValid) {
    if (mounted) {
      Navigator.pop(context, true); // Retornar éxito
    }
  } else {
    setState(() {
      _errorMessage = 'Código incorrecto. Intenta de nuevo.';
      _isVerifying = false;
    });
  }
}
```

### 5. `lib/providers/albergue_provider.dart`

ELIMINAR import y llamada a Supabase:

```dart
// ELIMINAR línea ~9:
// import '../services/supabase_service.dart';

// ELIMINAR líneas ~180-184 (dentro de método login):
// try {
//   await SupabaseService.signUpOrSignIn(usuario, password);
// } catch (_) {}
```

### 6. `lib/screens/dashboard_screen.dart`

ELIMINAR import y popup de email:

```dart
// ELIMINAR línea 14:
// import '../services/supabase_service.dart';

// ELIMINAR línea 26:
// bool _popupShown = false;

// REVERTIR initState a versión simple:
@override
void initState() {
  super.initState();
  cargarMascotas();
}

// ELIMINAR método completo _showUnverifiedEmailPopupIfNeeded()

// REVERTIR botón de seguridad (líneas ~87-118):
IconButton(
  icon: const Icon(Icons.security, color: Colors.white),
  tooltip: 'Configurar MFA',
  onPressed: () {
    if (albergue?.mfaEnabled == true) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('MFA Activado'),
          content: const Text(
            'La autenticación de dos factores ya está activada en tu cuenta.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MFASetupScreen(albergue: albergue!),
        ),
      ).then((mfaActivado) {
        if (mfaActivado == true) {
          setState(() {});
        }
      });
    }
  },
),
```

### 7. `lib/main.dart`

ELIMINAR inicialización y seed de Supabase:

```dart
// ELIMINAR import (línea ~8):
// import 'package:adopta_un_amigo/services/supabase_service.dart';

// ELIMINAR bloque completo de inicialización Supabase (líneas ~20-30):
// try {
//   await SupabaseService.initialize();
//   await SupabaseService.seedTestAuthUsers();
//   ...
// } catch (e) { ... }

// ELIMINAR línea de seed test albergues:
// await DBHelper.insertTestAlbergues();
```

### 8. `lib/database/db_helper.dart`

ELIMINAR método `insertTestAlbergues()` completo (líneas finales del archivo).

### 9. ELIMINAR Archivos de Supabase

```
lib/services/supabase_service.dart
lib/services/supabase_auth_service.dart (si existe)
lib/config/supabase_config.dart
MFA_SUPABASE_SETUP.md
EMAIL_AUTH_MIGRATION.md
```

## Ejecutar Después de Todos los Cambios

```powershell
flutter pub get
flutter clean
flutter run
```

## Resultado Final

- ✅ Campo "Usuario" en login y registro (NO email)
- ✅ MFA con Google Authenticator (QR local)
- ✅ Sin dependencia de Supabase
- ✅ Secretos almacenados en flutter_secure_storage
- ✅ Verificación TOTP local con package `otp`
