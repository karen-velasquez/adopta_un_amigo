import 'package:adopta_un_amigo/models/albergue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/albergue_provider.dart';
import '../database/db_helper.dart';
import '../services/encryption_service.dart';
import '../screens/mfa_setup_screen.dart';

/// Pantalla de Registro con Seguridad Mejorada
///
/// CONFIDENCIALIDAD: Validación de fortaleza de contraseñas
/// MFA: Opción de configurar autenticación multifactor
class RegistroAlbergueScreen extends ConsumerStatefulWidget {
  final Albergue? albergueParaEditar;
  const RegistroAlbergueScreen({Key? key, this.albergueParaEditar})
    : super(key: key);

  @override
  ConsumerState<RegistroAlbergueScreen> createState() =>
      _RegistroAlbergueScreenState();
}

class _RegistroAlbergueScreenState
    extends ConsumerState<RegistroAlbergueScreen> {
  final nombreController = TextEditingController();
  final usuarioController = TextEditingController();
  final passwordController = TextEditingController();
  final contactoController = TextEditingController();

  PasswordValidationResult? _passwordValidation;
  bool _showPasswordStrength = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    if (widget.albergueParaEditar != null) {
      nombreController.text = widget.albergueParaEditar!.nombre;
      usuarioController.text = widget.albergueParaEditar!.usuario;
      // NO mostrar contraseña hasheada
      contactoController.text = widget.albergueParaEditar!.contacto;
    }

    // Escuchar cambios en la contraseña para validación en tiempo real
    passwordController.addListener(() {
      if (passwordController.text.isNotEmpty) {
        setState(() {
          _passwordValidation = EncryptionService.validatePasswordStrength(
            passwordController.text,
          );
          _showPasswordStrength = true;
        });
      } else {
        setState(() {
          _showPasswordStrength = false;
        });
      }
    });
  }

  @override
  void dispose() {
    nombreController.dispose();
    usuarioController.dispose();
    passwordController.dispose();
    contactoController.dispose();
    super.dispose();
  }

  Future<void> _registrarOActualizar() async {
    // Validar campos vacíos
    if (nombreController.text.trim().isEmpty ||
        usuarioController.text.trim().isEmpty ||
        contactoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, complete todos los campos')),
      );
      return;
    }

    // Validar número de contacto - exactamente 7 dígitos
    if (!RegExp(r'^\d{7}$').hasMatch(contactoController.text.trim())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El número de contacto debe tener exactamente 7 dígitos',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Validar formato de User ID: alfanumérico + . _ - permitidos, 3-20 chars
    final usuario = usuarioController.text.trim();
    final usuarioRegex = RegExp(r'^[a-zA-Z0-9_.-]{3,20}$');
    if (!usuarioRegex.hasMatch(usuario)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El usuario debe tener entre 3 y 20 caracteres y sólo puede contener letras, números, puntos, guiones bajos o guiones.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final albergueNotifier = ref.read(albergueProvider.notifier);
    bool exito = false;

    if (widget.albergueParaEditar == null) {
      // REGISTRO NUEVO - Valida contraseña
      if (passwordController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La contraseña es obligatoria')),
        );
        return;
      }

      // Validar fortaleza de contraseña - CONFIDENCIALIDAD
      final validation = EncryptionService.validatePasswordStrength(
        passwordController.text,
      );

      if (!validation.isValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(validation.errors.first),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      // Mostrar indicador de carga
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      // Registrar nuevo albergue
      final result = await albergueNotifier.registrarAlbergue(
        nombreController.text.trim(),
        usuarioController.text.trim(),
        passwordController.text,
        contactoController.text.trim(),
      );

      // Cerrar indicador de carga
      if (mounted) Navigator.pop(context);

      if (result.success) {
        exito = true;

        // Preguntar si desea configurar MFA
        if (mounted) {
          final configurarMFA = await showDialog<bool>(
            context: context,
            builder:
                (context) => AlertDialog(
                  title: const Text('Seguridad Adicional'),
                  content: const Text(
                    '¿Deseas activar la autenticación de dos factores (MFA) '
                    'para mayor seguridad?\n\n'
                    'Podrás hacerlo más tarde desde tu perfil.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Ahora no'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                      ),
                      child: const Text('Configurar MFA'),
                    ),
                  ],
                ),
          );

          if (configurarMFA == true) {
            // Obtener el albergue recién creado para MFA
            final albergue = await DBHelper.loginAlbergue(
              usuarioController.text.trim(),
              passwordController.text,
            );

            if (albergue != null && mounted) {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MFASetupScreen(albergue: albergue),
                ),
              );
            }
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } else {
      // ACTUALIZACIÓN - Solo actualiza si se proporciona nueva contraseña
      Albergue albergueEditado;

      if (passwordController.text.trim().isNotEmpty) {
        // Cambiar contraseña - validar fortaleza
        final validation = EncryptionService.validatePasswordStrength(
          passwordController.text,
        );

        if (!validation.isValid) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(validation.errors.first),
              backgroundColor: Colors.orange,
            ),
          );
          return;
        }

        // Generar nuevo hash
        final salt = EncryptionService.generateSalt();
        final hashedPassword = EncryptionService.hashPassword(
          passwordController.text,
          salt,
        );

        albergueEditado = widget.albergueParaEditar!.copyWith(
          nombre: nombreController.text.trim(),
          usuario: usuarioController.text.trim(),
          password: hashedPassword,
          passwordSalt: salt,
          contacto: contactoController.text.trim(),
          lastPasswordChange: DateTime.now(),
        );
      } else {
        // Mantener contraseña actual
        albergueEditado = widget.albergueParaEditar!.copyWith(
          nombre: nombreController.text.trim(),
          usuario: usuarioController.text.trim(),
          contacto: contactoController.text.trim(),
        );
      }

      final actualizado = await albergueNotifier.actualizarPerfil(
        albergueEditado,
      );
      if (actualizado) {
        exito = true;
      }
    }

    if (exito) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.albergueParaEditar == null
                  ? '✓ Albergue registrado con éxito'
                  : '✓ Perfil actualizado con éxito',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }

      if (widget.albergueParaEditar == null) {
        _limpiarFormulario();
      } else {
        if (mounted) Navigator.pop(context, true);
      }
    }
  }

  void _limpiarFormulario() {
    nombreController.clear();
    usuarioController.clear();
    passwordController.clear();
    contactoController.clear();

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final esEdicion = widget.albergueParaEditar != null;

    return Scaffold(
      backgroundColor: const Color(0xFFf5f5f5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF678c99),
        title: Text(
          esEdicion ? "Editar Albergue" : "Registro de Albergue",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTextField(nombreController, 'Nombre del albergue'),
              const SizedBox(height: 20),
              _buildTextField(usuarioController, 'Usuario'),
              const SizedBox(height: 20),

              // Campo de contraseña con validación
              TextField(
                controller: passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText:
                      widget.albergueParaEditar == null
                          ? 'Contraseña'
                          : 'Nueva Contraseña (dejar vacío para mantener)',
                  labelStyle: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF678c99)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                ),
                style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
              ),

              // Indicador de fortaleza de contraseña
              if (_showPasswordStrength && _passwordValidation != null) ...[
                const SizedBox(height: 8),
                _buildPasswordStrengthIndicator(_passwordValidation!),
              ],

              const SizedBox(height: 30),

              Text(
                "Número de contacto",
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 10),

              TextField(
                controller: contactoController,
                decoration: InputDecoration(
                  labelText: 'Contacto',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF678c99)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 30),
              ElevatedButton(
                onPressed: _registrarOActualizar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF678c99),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  esEdicion ? "Guardar cambios" : "Registrar albergue",
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    bool isPassword = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF678c99)),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
    );
  }

  /// Widget de indicador de fortaleza de contraseña
  Widget _buildPasswordStrengthIndicator(PasswordValidationResult validation) {
    Color strengthColor;
    String strengthText;
    double strengthValue;

    switch (validation.strength) {
      case PasswordStrength.weak:
        strengthColor = Colors.red;
        strengthText = 'Débil';
        strengthValue = 0.33;
        break;
      case PasswordStrength.medium:
        strengthColor = Colors.orange;
        strengthText = 'Media';
        strengthValue = 0.66;
        break;
      case PasswordStrength.strong:
        strengthColor = Colors.green;
        strengthText = 'Fuerte';
        strengthValue = 1.0;
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Barra de progreso
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: strengthValue,
                  backgroundColor: Colors.grey[300],
                  valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                  minHeight: 6,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              strengthText,
              style: TextStyle(
                color: strengthColor,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),

        // Errores de validación
        if (validation.errors.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...validation.errors.map(
            (error) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 16,
                    color: Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.orange,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
