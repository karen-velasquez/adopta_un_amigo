import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'albergue_provider.dart';
import 'adoptante_provider.dart';

/// Enum para los roles del sistema
enum UserRole { albergue, adoptante, invitado, ninguno }

/// Provider que determina el rol actual del usuario logueado
final userRoleProvider = Provider<UserRole>((ref) {
  final albergue = ref.watch(albergueProvider);
  final adoptante = ref.watch(adoptanteProvider);
  if (albergue != null) return UserRole.albergue;
  if (adoptante != null) return UserRole.adoptante;
  return UserRole.ninguno;
});
