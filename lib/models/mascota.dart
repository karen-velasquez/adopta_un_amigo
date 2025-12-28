class Mascota {
  final int? id;
  final String nombre;
  final String raza;
  final String? genero;
  final String fechaNacimiento; // <-- Debe ser String
  final String? descripcion;
  final String estado;
  final String? imagenPath;
  final int albergueId;

  Mascota({
    this.id,
    required this.nombre,
    required this.raza,
    this.genero,
    required this.fechaNacimiento,
    this.descripcion,
    required this.estado,
    this.imagenPath,
    required this.albergueId,
  });
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'albergue_id': albergueId,
      'nombre': nombre,
      'raza': raza,
      'genero': genero,
      'fecha_nacimiento': fechaNacimiento,
      'descripcion': descripcion,
      'estado': estado,
      'imagen_path': imagenPath,
    };
  }

  factory Mascota.fromMap(Map<String, dynamic> map) {
    return Mascota(
      id: map['id'],
      albergueId: map['albergue_id'],
      nombre: map['nombre'],
      raza: map['raza'],
      genero: map['genero'],
      fechaNacimiento: map['fecha_nacimiento'],
      descripcion: map['descripcion'],
      estado: map['estado'],
      imagenPath: map['imagen_path'],
    );
  }
}
