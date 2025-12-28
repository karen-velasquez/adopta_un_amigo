import 'package:adopta_un_amigo/providers/albergue_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/mascota.dart';
import '../database/db_helper.dart';

// Lista de mascotas de un albergue
final mascotasProvider = FutureProvider.family<List<Mascota>, int>((
  ref,
  albergueId,
) async {
  return await DBHelper.obtenerMascotasPorAlbergue(albergueId);
});

// O lista de todas las mascotas (modo invitado)
final todasLasMascotasProvider = FutureProvider((ref) async {
  final albergue = ref.watch(albergueProvider);

  if (albergue != null) {
    // Albergue logueado → solo sus mascotas
    return await DBHelper.obtenerMascotasPorAlbergue(albergue.id!);
  } else {
    // Invitado → todas las mascotas
    return await DBHelper.obtenerTodasLasMascotas();
  }
});
