import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import '../providers/albergue_provider.dart';
import '../providers/adoptante_provider.dart';
import '../screens/dashboard_screen.dart';
import '../screens/mfa_verification_screen.dart';
import '../screens/password_change_screen.dart';
import '../services/encryption_service.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _nombreController = TextEditingController();
  final _usuarioController = TextEditingController();
  final _passwordController = TextEditingController();
  final _contactoController = TextEditingController();

  bool _esRegistro = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String _tipoUsuario = 'albergue'; // 'albergue' o 'adoptante'

  PasswordValidationResult? _passwordValidation;
  bool _showPasswordStrength = false;

  @override
  void initState() {
    super.initState();
    // Escuchar cambios en la contraseña para validación en tiempo real
    _passwordController.addListener(() {
      if (_passwordController.text.isNotEmpty && _esRegistro) {
        setState(() {
          _passwordValidation = EncryptionService.validatePasswordStrength(
            _passwordController.text,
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
    _nombreController.dispose();
    _usuarioController.dispose();
    _passwordController.dispose();
    _contactoController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    // Validar campos vacíos
    if (_usuarioController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor completa todos los campos'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    if (_tipoUsuario == 'albergue') {
      // Login de albergue
      final result = await ref.read(albergueProvider.notifier).login(
            _usuarioController.text.trim(),
            _passwordController.text,
          );

      setState(() {
        _isLoading = false;
      });

      if (result.success) {
        // Si la contraseña está expirada, forzar cambio antes de continuar
        if (result.passwordExpired == true && result.albergue != null) {
          final actualizado = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PasswordChangeScreen(
                albergue: result.albergue!,
              ),
            ),
          );
          if (actualizado == null) return; // Usuario canceló
          // Actualizar el provider con el nuevo albergue
          ref.read(albergueProvider.notifier).setAlbergue(actualizado);
          // Si requiere MFA, seguir flujo normal
          if (result.requiresMFA) {
            final mfaVerified = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MFAVerificationScreen(
                  albergue: actualizado,
                ),
              ),
            );
            if (mfaVerified == true) {
              ref.read(albergueProvider.notifier).completeMFALogin(actualizado);
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DashboardScreen(),
                  ),
                );
              }
            }
          } else {
            if (mounted) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => const DashboardScreen(),
                ),
              );
            }
          }
          return;
        }
        if (result.requiresMFA) {
          // Requiere verificación MFA
          if (mounted) {
            final mfaVerified = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MFAVerificationScreen(
                  albergue: result.albergue!,
                ),
              ),
            );

            if (mfaVerified == true) {
              // MFA exitoso
              ref.read(albergueProvider.notifier).completeMFALogin(result.albergue!);

              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DashboardScreen(),
                  ),
                );
              }
            }
          }
        } else {
          // Login exitoso sin MFA
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => const DashboardScreen(),
              ),
            );
          }
        }
      } else {
        // Login fallido
        if (mounted) {
          final msg = result.isRateLimited
              ? 'Demasiados intentos. Espera unos minutos e intenta de nuevo.'
              : 'Usuario o contraseña incorrectos, o error inesperado. Intenta nuevamente.';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: result.isRateLimited ? Colors.red : Colors.orange,
              duration: Duration(
                seconds: result.isRateLimited ? 5 : 3,
              ),
            ),
          );
        }
      }
    } else {
      // Login de adoptante
      final provider = ref.read(adoptanteProvider.notifier);
      final error = await provider.login(
        _usuarioController.text.trim(),
        _passwordController.text,
      );

      setState(() {
        _isLoading = false;
      });

      if (error == null && mounted) {
        // Login exitoso - ir a dashboard como invitado pero con datos de adoptante
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const DashboardScreen(esInvitado: true),
          ),
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Usuario o contraseña incorrectos. Intenta nuevamente.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    }
  }

  Future<void> _registrar() async {
    // Validar campos vacíos
    if (_nombreController.text.trim().isEmpty ||
        _usuarioController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty ||
        _contactoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor completa todos los campos'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Validar número de contacto - exactamente 7 dígitos
    if (!RegExp(r'^\d{7}$').hasMatch(_contactoController.text.trim())) {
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

    // Validar formato de User ID
    final usuario = _usuarioController.text.trim();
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

    // Validar fortaleza de contraseña
    final validation = EncryptionService.validatePasswordStrength(
      _passwordController.text,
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

    setState(() {
      _isLoading = true;
    });

    if (_tipoUsuario == 'albergue') {
      // Registro de albergue
      final albergueNotifier = ref.read(albergueProvider.notifier);
      final result = await albergueNotifier.registrarAlbergue(
        _nombreController.text.trim(),
        _usuarioController.text.trim(),
        _passwordController.text,
        _contactoController.text.trim(),
      );

      setState(() {
        _isLoading = false;
      });

      if (result.success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✓ Registro exitoso, ahora puedes iniciar sesión'),
              backgroundColor: Colors.green,
            ),
          );
          setState(() {
            _esRegistro = false;
            _nombreController.clear();
            _usuarioController.clear();
            _passwordController.clear();
            _contactoController.clear();
          });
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
      // Registro de adoptante
      final provider = ref.read(adoptanteProvider.notifier);
      final error = await provider.registrarAdoptante(
        _nombreController.text.trim(),
        _usuarioController.text.trim(),
        _passwordController.text,
        _contactoController.text.trim(),
      );

      setState(() {
        _isLoading = false;
      });

      if (error == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Registro exitoso, ahora puedes iniciar sesión'),
            backgroundColor: Colors.green,
          ),
        );
        setState(() {
          _esRegistro = false;
          _nombreController.clear();
          _usuarioController.clear();
          _passwordController.clear();
          _contactoController.clear();
        });
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error ?? 'Error al registrar'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFb8c7cc),
      appBar: AppBar(
        backgroundColor: const Color(0xFF678c99),
        title: Text(
          _esRegistro ? 'Registro' : 'Iniciar Sesión',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Animación
                SizedBox(
                  height: 120,
                  child: Lottie.asset('assets/lottie/dog_animation.json'),
                ),
                const SizedBox(height: 16),

                Text(
                  _esRegistro
                      ? 'Regístrate en Adopta un Amigo'
                      : 'Bienvenido a Adopta un Amigo',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF678c99),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Selector de tipo de usuario
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFb8c7cc).withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _tipoUsuario == 'albergue'
                                  ? Icons.home_filled
                                  : Icons.person,
                              color: const Color(0xFF678c99),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _tipoUsuario,
                                  isExpanded: true,
                                  icon: const Icon(Icons.arrow_drop_down),
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF678c99),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'albergue',
                                      child: Text('Soy Albergue'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'adoptante',
                                      child: Text('Soy Adoptante'),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    setState(() {
                                      _tipoUsuario = value!;
                                    });
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Campo de nombre (solo en registro)
                      if (_esRegistro) ...[
                        _buildTextField(
                          _nombreController,
                          _tipoUsuario == 'albergue'
                              ? 'Nombre del Albergue'
                              : 'Nombre del Adoptante',
                          Icons.badge,
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Campo de usuario
                      _buildTextField(
                        _usuarioController,
                        'Usuario',
                        Icons.account_circle,
                      ),
                      const SizedBox(height: 20),

                      // Campo de contraseña con validación
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          labelStyle: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                          prefixIcon: const Icon(Icons.lock),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: const BorderSide(
                              color: Color(0xFF678c99),
                            ),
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

                      // Indicador de fortaleza de contraseña (solo en registro)
                      if (_showPasswordStrength &&
                          _passwordValidation != null &&
                          _esRegistro) ...[
                        const SizedBox(height: 8),
                        _buildPasswordStrengthIndicator(_passwordValidation!),
                      ],

                      // Campo de contacto (solo en registro)
                      if (_esRegistro) ...[
                        const SizedBox(height: 20),
                        _buildTextField(
                          _contactoController,
                          'Contacto (7 dígitos)',
                          Icons.phone,
                          keyboardType: TextInputType.number,
                        ),
                      ],

                      const SizedBox(height: 30),
                      ElevatedButton(
                        onPressed: _isLoading
                            ? null
                            : (_esRegistro ? _registrar : _login),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF678c99),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          disabledBackgroundColor: Colors.grey,
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(
                                _esRegistro ? 'Registrarse' : 'Iniciar sesión',
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _esRegistro = !_esRegistro;
                            _showPasswordStrength = false;
                          });
                        },
                        child: Text(
                          _esRegistro
                              ? '¿Ya tienes cuenta? Inicia sesión'
                              : '¿No tienes cuenta? Regístrate',
                          style: GoogleFonts.poppins(
                            color: const Color(0xFF678c99),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF678c99)),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
    );
  }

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
