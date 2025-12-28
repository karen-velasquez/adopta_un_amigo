import 'package:adopta_un_amigo/screens/login_screen.dart';
import 'package:adopta_un_amigo/screens/registro_albergue_screen.dart';
import 'package:adopta_un_amigo/screens/backup_screen.dart';
import 'package:adopta_un_amigo/screens/mfa_setup_screen.dart';
import 'package:adopta_un_amigo/screens/password_change_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/mascota.dart';
import '../providers/albergue_provider.dart';
import '../providers/adoptante_provider.dart';
import '../providers/user_role_provider.dart';
import '../database/db_helper.dart';
import 'mascota_form_screen.dart';
import 'dart:io';

class DashboardScreen extends ConsumerStatefulWidget {
  final bool esInvitado;

  const DashboardScreen({super.key, this.esInvitado = false});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  List<Mascota> mascotas = [];
  String filtroActual = 'TODOS'; // Estado para filtro

  Future<void> cargarMascotas() async {
    final albergue = ref.read(albergueProvider);
    List<Mascota> lista =
        widget.esInvitado
            ? await DBHelper.obtenerTodasLasMascotas()
            : await DBHelper.obtenerMascotasPorAlbergue(albergue!.id!);

    if (filtroActual == 'DISPONIBLES') {
      lista =
          lista.where((m) => m.estado.toLowerCase() == 'disponible').toList();
    } else if (filtroActual == 'ADOPTADOS') {
      lista = lista.where((m) => m.estado.toLowerCase() == 'adoptado').toList();
    }

    setState(() {
      mascotas = lista;
    });
  }

  @override
  void initState() {
    super.initState();
    cargarMascotas();
  }

  @override
  Widget build(BuildContext context) {
    final albergue = ref.watch(albergueProvider);
    final adoptante = ref.watch(adoptanteProvider);
    final userRole = ref.watch(userRoleProvider);

    // Título y acciones según rol
    String titulo;
    List<Widget> acciones = [];
    if (widget.esInvitado) {
      titulo = "Mascotas Disponibles";
    } else if (userRole == UserRole.albergue) {
      titulo = "Albergue: ${albergue?.nombre ?? ''}";
      acciones = [
        IconButton(
          icon: const Icon(Icons.security, color: Colors.white),
          tooltip: 'Configurar MFA',
          onPressed: () {
            if (albergue?.mfaEnabled == true) {
              showDialog(
                context: context,
                builder:
                    (context) => AlertDialog(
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
                if (mfaActivado == true) setState(() {});
              });
            }
          },
        ),
        IconButton(
          icon: const Icon(Icons.backup, color: Colors.white),
          tooltip: 'Copias de seguridad',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BackupScreen()),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.edit, color: Colors.white),
          tooltip: 'Editar datos del albergue',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) => RegistroAlbergueScreen(albergueParaEditar: albergue),
              ),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.password, color: Colors.white),
          tooltip: 'Cambiar contraseña',
          onPressed: () async {
            final actualizado = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PasswordChangeScreen(albergue: albergue!),
              ),
            );
            if (actualizado != null) {
              ref.read(albergueProvider.notifier).setAlbergue(actualizado);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Contraseña actualizada correctamente'),
                  backgroundColor: Colors.green,
                ),
              );
            }
          },
        ),
      ];
    } else if (userRole == UserRole.adoptante) {
      titulo = "Adoptante: ${adoptante?.nombre ?? ''}";
      // Aquí puedes agregar acciones específicas para adoptante si lo deseas
    } else {
      titulo = "Mascotas Disponibles";
    }

    acciones.add(
      IconButton(
        icon: Icon(
          widget.esInvitado || userRole == UserRole.adoptante
              ? Icons.home
              : Icons.logout,
          color: Colors.white,
        ),
        tooltip:
            widget.esInvitado || userRole == UserRole.adoptante
                ? 'Inicio'
                : 'Cerrar sesión',
        onPressed: () {
          if (widget.esInvitado || userRole == UserRole.adoptante) {
            ref.read(adoptanteProvider.notifier).logout();
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => LoginScreen()),
              (route) => false,
            );
          } else {
            ref.read(albergueProvider.notifier).logout();
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => LoginScreen()),
              (route) => false,
            );
          }
        },
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFb8c7cc),
      appBar: AppBar(
        backgroundColor: const Color(0xFF678c99),
        centerTitle: true,
        elevation: 4,
        shadowColor: Colors.black.withOpacity(0.3),
        title: Text(
          titulo,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 20,
            letterSpacing: 0.5,
          ),
        ),
        actions: acciones,
      ),

      body: Column(
        children: [
          // Fila de botones filtro
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children:
                  ['TODOS', 'DISPONIBLES', 'ADOPTADOS'].map((texto) {
                    final bool seleccionado = filtroActual == texto;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              seleccionado
                                  ? const Color(0xFF678c99)
                                  : Colors.grey[400],
                        ),
                        onPressed: () {
                          setState(() {
                            filtroActual = texto;
                          });
                          cargarMascotas();
                        },
                        child: Text(
                          texto,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),

          // Lista de mascotas o mensaje vacío
          Expanded(
            child:
                mascotas.isEmpty
                    ? const Center(
                      child: Text(
                        "No hay mascotas registradas.",
                        style: TextStyle(color: Colors.black54),
                      ),
                    )
                    : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: mascotas.length,
                      itemBuilder: (_, index) {
                        final m = mascotas[index];
                        return GestureDetector(
                          onTap:
                              widget.esInvitado
                                  ? () {
                                    showDialog(
                                      context: context,
                                      builder:
                                          (_) => AlertDialog(
                                            backgroundColor: const Color(
                                              0xFFfff1cf,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            title: Center(
                                              child: Text(
                                                m.nombre,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 24,
                                                  fontWeight: FontWeight.bold,
                                                  color: const Color(
                                                    0xFF678c99,
                                                  ),
                                                  height: 1.8,
                                                ),
                                              ),
                                            ),
                                            content: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                m.imagenPath != null
                                                    ? ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      child: Image.file(
                                                        File(m.imagenPath!),
                                                        height: 400,
                                                      ),
                                                    )
                                                    : const Icon(
                                                      Icons.pets,
                                                      size: 60,
                                                      color: Color(0xFF678c99),
                                                    ),
                                                const SizedBox(height: 16),
                                                Text(
                                                  "Raza: ${m.raza}",
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 16,
                                                    height: 2.0,
                                                  ),
                                                ),
                                                Text(
                                                  "Edad: ${_calcularEdad(m.fechaNacimiento)}",
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 16,
                                                    height: 2.0,
                                                  ),
                                                ),
                                                estadoEtiqueta(m.estado),
                                              ],
                                            ),
                                            actionsAlignment:
                                                MainAxisAlignment.center,
                                            actions: [
                                              TextButton(
                                                style: TextButton.styleFrom(
                                                  backgroundColor: const Color(
                                                    0xFFb59e67,
                                                  ),
                                                  foregroundColor: Colors.white,
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 24,
                                                        vertical: 12,
                                                      ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                ),
                                                onPressed:
                                                    () =>
                                                        Navigator.pop(context),
                                                child: Text(
                                                  "Cerrar",
                                                  style: GoogleFonts.poppins(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                    );
                                  }
                                  : null,
                          child: Card(
                            color: const Color(0xFFFFF1CF),
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child:
                                        m.imagenPath != null
                                            ? Image.file(
                                              File(m.imagenPath!),
                                              width: 80,
                                              height: 80,
                                              fit: BoxFit.cover,
                                            )
                                            : Container(
                                              width: 80,
                                              height: 80,
                                              color: const Color(0xFFD6C292),
                                              child: const Icon(
                                                Icons.pets,
                                                size: 40,
                                              ),
                                            ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.nombre,
                                          style: GoogleFonts.poppins(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          "Raza: ${m.raza}",
                                          style: GoogleFonts.poppins(
                                            fontSize: 14,
                                            height: 2.0,
                                          ),
                                        ),
                                        estadoEtiqueta(m.estado),
                                      ],
                                    ),
                                  ),
                                  if (!widget.esInvitado)
                                    Column(
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.edit,
                                            color: Colors.black54,
                                          ),
                                          onPressed: () async {
                                            await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder:
                                                    (_) => MascotaFormScreen(
                                                      mascota: m,
                                                    ),
                                              ),
                                            );
                                            cargarMascotas();
                                          },
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete,
                                            color: Colors.redAccent,
                                          ),
                                          onPressed: () async {
                                            await DBHelper.eliminarMascota(
                                              m.id!,
                                            );
                                            cargarMascotas();
                                          },
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
          ),
        ],
      ),
      floatingActionButton:
          (userRole == UserRole.albergue)
              ? FloatingActionButton(
                backgroundColor: const Color(0xFFb59e67),
                child: const Icon(Icons.add),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MascotaFormScreen(),
                    ),
                  );
                  cargarMascotas();
                },
              )
              : null,
    );
  }

  String _calcularEdad(String fechaNacimientoStr) {
    final nacimiento = DateTime.tryParse(fechaNacimientoStr);
    if (nacimiento == null) return "Desconocida";
    final ahora = DateTime.now();
    final edad = ahora.difference(nacimiento).inDays ~/ 365;
    return '$edad años';
  }

  Widget estadoEtiqueta(String estado) {
    final bool disponible = estado.toLowerCase() == 'disponible';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color:
            disponible
                ? Colors.green
                : const Color(0xFF6E6E6E), // verde o plomo
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 4,
            offset: const Offset(2, 2),
          ),
        ],
      ),
      child: Text(
        disponible ? 'DISPONIBLE' : 'ADOPTADO',
        style: GoogleFonts.poppins(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 16,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}
