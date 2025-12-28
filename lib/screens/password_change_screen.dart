import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/albergue.dart';
import '../providers/albergue_provider.dart';
import '../services/encryption_service.dart';
import '../database/db_helper.dart';

class PasswordChangeScreen extends ConsumerStatefulWidget {
  final Albergue albergue;
  const PasswordChangeScreen({super.key, required this.albergue});

  @override
  ConsumerState<PasswordChangeScreen> createState() =>
      _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends ConsumerState<PasswordChangeScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isLoading = false;
  String? _error;
  PasswordValidationResult? _validation;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_validate);
  }

  void _validate() {
    setState(() {
      _validation = EncryptionService.validatePasswordStrength(
        _passwordController.text,
      );
    });
  }

  Future<void> _cambiarPassword() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final newPass = _passwordController.text;
    final confirm = _confirmController.text;
    if (newPass != confirm) {
      setState(() {
        _error = 'Las contraseñas no coinciden';
        _isLoading = false;
      });
      return;
    }
    if (_validation == null || !_validation!.isValid) {
      setState(() {
        _error = 'La contraseña no cumple los requisitos';
        _isLoading = false;
      });
      return;
    }
    // Verificar historial (últimas 3)
    final ultimos = await DBHelper.obtenerUltimosHashes(
      widget.albergue.id!,
      cantidad: 3,
    );
    for (final oldHash in ultimos) {
      if (EncryptionService.verifyPassword(
        newPass,
        oldHash,
        widget.albergue.passwordSalt,
      )) {
        setState(() {
          _error = 'No puedes reutilizar una de tus últimas 3 contraseñas.';
          _isLoading = false;
        });
        return;
      }
    }
    // Generar nuevo hash y salt
    final newSalt = EncryptionService.generateSalt();
    final newHash = EncryptionService.hashPassword(newPass, newSalt);
    final actualizado = widget.albergue.copyWith(
      password: newHash,
      passwordSalt: newSalt,
      lastPasswordChange: DateTime.now(),
    );
    await DBHelper.actualizarAlbergue(actualizado);
    await DBHelper.guardarPasswordEnHistorial(widget.albergue.id!, newHash);
    if (mounted) Navigator.pop(context, actualizado);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cambiar contraseña expirada'),
        backgroundColor: Colors.orange,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.lock_reset, size: 80, color: Colors.orange),
            const SizedBox(height: 16),
            const Text(
              'Por seguridad, debes cambiar tu contraseña (expirada).',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Nueva contraseña'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmar contraseña',
              ),
            ),
            if (_validation != null && !_validation!.isValid)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _validation!.errors.join('\n'),
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isLoading ? null : _cambiarPassword,
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
              child:
                  _isLoading
                      ? const CircularProgressIndicator()
                      : const Text('Cambiar contraseña'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }
}
