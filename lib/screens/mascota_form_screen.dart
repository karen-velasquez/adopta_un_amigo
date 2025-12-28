import '../utils/input_sanitizer.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/mascota.dart';
import '../providers/albergue_provider.dart';
import '../database/db_helper.dart';

class MascotaFormScreen extends ConsumerStatefulWidget {
  final Mascota? mascota;

  const MascotaFormScreen({super.key, this.mascota});

  @override
  ConsumerState<MascotaFormScreen> createState() => _MascotaFormScreenState();
}

class _MascotaFormScreenState extends ConsumerState<MascotaFormScreen> {
  final nombreCtrl = TextEditingController();
  final razaCtrl = TextEditingController();
  DateTime? fechaNacimiento;
  String estado = 'disponible';
  File? imagen;

  void _mostrarError(String mensaje) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: Colors.redAccent,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.mascota != null) {
      nombreCtrl.text = widget.mascota!.nombre;
      razaCtrl.text = widget.mascota!.raza;
      fechaNacimiento = DateTime.tryParse(widget.mascota!.fechaNacimiento);
      estado = widget.mascota!.estado;
      if (widget.mascota!.imagenPath != null) {
        imagen = File(widget.mascota!.imagenPath!);
      }
    }
  }

  Future<void> _tomarFoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera);
    if (picked != null) {
      setState(() {
        imagen = File(picked.path);
      });
    }
  }

  Future<void> _guardar() async {
    final albergue = ref.read(albergueProvider);
    if (albergue == null) return;

    // Validaciones
    if (nombreCtrl.text.trim().isEmpty) {
      _mostrarError("Por favor, ingresa el nombre");
      return;
    }
    if (razaCtrl.text.trim().isEmpty) {
      _mostrarError("Por favor, ingresa la raza");
      return;
    }
    if (fechaNacimiento == null) {
      _mostrarError("Por favor, selecciona la fecha de nacimiento");
      return;
    }
    if (estado.trim().isEmpty) {
      _mostrarError("Por favor, selecciona el estado");
      return;
    }
    if (imagen == null) {
      _mostrarError("Por favor, toma una foto de la mascota");
      return;
    }

    // Sanitizar entradas
    final safeNombre = InputSanitizer.sanitizeText(nombreCtrl.text.trim());
    final safeRaza = InputSanitizer.sanitizeText(razaCtrl.text.trim());

    final mascota = Mascota(
      id: widget.mascota?.id,
      nombre: safeNombre,
      raza: safeRaza,
      fechaNacimiento: fechaNacimiento!.toIso8601String(),
      estado: estado,
      imagenPath: imagen?.path,
      albergueId: albergue.id!,
    );

    if (mascota.id == null) {
      await DBHelper.insertarMascota(mascota);
    } else {
      await DBHelper.actualizarMascota(mascota);
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFb8c7cc),
      appBar: AppBar(
        backgroundColor: const Color(0xFF678c99),
        title: Text(
          widget.mascota == null ? "Registrar Mascota" : "Editar Mascota",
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
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFfff1cf),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            children: [
              TextField(
                controller: nombreCtrl,
                decoration: InputDecoration(
                  labelText: 'Nombre',
                  labelStyle: GoogleFonts.poppins(),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: razaCtrl,
                decoration: InputDecoration(
                  labelText: 'Raza',
                  labelStyle: GoogleFonts.poppins(),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Fecha Nacimiento: ${fechaNacimiento != null ? "${fechaNacimiento!.toLocal()}".split(" ")[0] : "No seleccionada"}",
                      style: GoogleFonts.poppins(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.calendar_today),
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: fechaNacimiento ?? DateTime(2020),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (date != null) {
                        setState(() {
                          fechaNacimiento = date;
                        });
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: estado,
                decoration: InputDecoration(
                  labelText: 'Estado',
                  labelStyle: GoogleFonts.poppins(),
                  border: const OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'disponible',
                    child: Text('Disponible'),
                  ),
                  DropdownMenuItem(value: 'adoptado', child: Text('Adoptado')),
                ],
                onChanged: (value) {
                  setState(() {
                    estado = value!;
                  });
                },
              ),
              const SizedBox(height: 16),
              imagen != null
                  ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(imagen!, height: 150),
                  )
                  : Text("Sin imagen", style: GoogleFonts.poppins()),
              const SizedBox(height: 10),
              TextButton.icon(
                icon: const Icon(Icons.camera_alt),
                label: Text(
                  "Tomar Foto",
                  style: GoogleFonts.poppins(color: const Color(0xFF678c99)),
                ),
                onPressed: _tomarFoto,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                icon: const Icon(Icons.save),
                label: Text(
                  "Guardar",
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFb59e67),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 40,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _guardar,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
