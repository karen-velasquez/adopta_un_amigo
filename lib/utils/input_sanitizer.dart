/// Utilidad para sanitizar entradas de usuario y evitar inyección o XSS
class InputSanitizer {
  /// Permite solo letras, números, espacios y algunos signos básicos
  static String sanitizeText(String input) {
    final regex = RegExp(r'[^a-zA-Z0-9 áéíóúÁÉÍÓÚñÑ.,\-@_]');
    return input.replaceAll(regex, '');
  }

  /// Permite solo letras, números, guion, punto, guion bajo (para usuario)
  static String sanitizeUsername(String input) {
    final regex = RegExp(r'[^a-zA-Z0-9_.-]');
    return input.replaceAll(regex, '');
  }

  /// Elimina cualquier etiqueta HTML
  static String stripHtml(String input) {
    final regex = RegExp(r'<[^>]*>', multiLine: true, caseSensitive: false);
    return input.replaceAll(regex, '');
  }
}
