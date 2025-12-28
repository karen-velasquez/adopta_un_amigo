import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/mfa_service.dart';
import '../models/albergue.dart';
import '../services/integrity_service.dart';
import '../database/db_helper.dart';

/// Pantalla de Verificación MFA con Google Authenticator
///
/// Se muestra después del login cuando el usuario tiene MFA habilitado
/// Solicita el código TOTP de 6 dígitos generado localmente
class MFAVerificationScreen extends StatefulWidget {
  final Albergue albergue;

  const MFAVerificationScreen({super.key, required this.albergue});

  @override
  State<MFAVerificationScreen> createState() => _MFAVerificationScreenState();
}

class _MFAVerificationScreenState extends State<MFAVerificationScreen> {
  final _codeController = TextEditingController();
  bool _isVerifying = false;
  String? _errorMessage;

  Future<void> _verifyCode() async {
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final code = _codeController.text.trim();

    // Validar formato
    if (code.length != 6) {
      setState(() {
        _errorMessage = 'El código debe tener 6 dígitos';
        _isVerifying = false;
      });
      return;
    }

    try {
      // Obtener el secreto almacenado
      final secret = await MFAService.getSecret(widget.albergue.id!);

      if (secret == null) {
        setState(() {
          _errorMessage = 'No se encontró configuración MFA';
          _isVerifying = false;
        });
        return;
      }

      // Verificar código TOTP localmente
      final isValid = MFAService.verifyTOTP(secret, code);

      if (isValid) {
        // Verificación exitosa
        if (mounted) {
          Navigator.pop(context, true); // Retornar éxito
        }
      } else {
        setState(() {
          _errorMessage = 'Código incorrecto';
          _isVerifying = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al verificar código: $e';
        _isVerifying = false;
      });
    }
  }

  Future<void> _useRecoveryCode() async {
    final codeController = TextEditingController();
    final res = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Usar código de recuperación'),
            content: TextField(
              controller: codeController,
              decoration: const InputDecoration(
                hintText: 'Ingresa tu código de recuperación',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Usar'),
              ),
            ],
          ),
    );

    if (res != true) return;
    final code = codeController.text.trim();
    if (code.isEmpty) return;

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final ok = await MFAService.verifyAndConsumeBackupCode(
        widget.albergue.id!,
        code,
      );
      if (ok) {
        // Log de auditoría
        final auditLog = IntegrityService.createAuditLog(
          userId: widget.albergue.usuario,
          action: 'MFA_RECOVERY_USED',
          details: 'Se utilizó un código de recuperación para iniciar sesión',
        );
        await DBHelper.insertarAuditLog(auditLog.toJson());

        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          _errorMessage = 'Código de recuperación inválido';
          _isVerifying = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al verificar código: $e';
        _isVerifying = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verificación MFA'),
        backgroundColor: Colors.purple,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context, false),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Icono
            const Icon(Icons.shield, size: 80, color: Colors.purple),
            const SizedBox(height: 24),

            // Título
            const Text(
              'Autenticación de Dos Factores',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),

            // Descripción
            const Text(
              'Ingresa el código de 6 dígitos de tu app de autenticación',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),

            // Campo de código
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              autofocus: true,
              style: const TextStyle(
                fontSize: 28,
                letterSpacing: 4,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: '000000',
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(width: 2),
                ),
                errorText: _errorMessage,
                prefixIcon: const Icon(Icons.security, color: Colors.purple),
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => _verifyCode(),
            ),
            const SizedBox(height: 24),

            // Botón de verificar
            ElevatedButton(
              onPressed: _isVerifying ? null : _verifyCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child:
                  _isVerifying
                      ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                      : const Text('Verificar', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 32),

            // Información adicional
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: Colors.blue[700]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'El código se actualiza cada 30 segundos en tu app de autenticación (Google Authenticator, Authy, etc.).',
                      style: TextStyle(fontSize: 12, color: Colors.blue[700]),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }
}
