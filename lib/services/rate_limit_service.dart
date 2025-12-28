/// Servicio de Rate Limiting - DISPONIBILIDAD (Tríada CIA)
///
/// Implementa:
/// - Protección contra ataques de fuerza bruta
/// - Limitación de intentos de login
/// - Bloqueo temporal de cuentas
/// - Protección contra DoS (Denial of Service)
/// - Sistema de cooldown progresivo
class RateLimitService {
  // Almacenamiento en memoria de intentos (en producción usar base de datos)
  static final Map<String, List<DateTime>> _loginAttempts = {};
  static final Map<String, DateTime> _accountLockouts = {};

  // Configuración de límites
  static const int maxAttemptsPerMinute = 5;
  static const int maxAttemptsPerHour = 20;
  static const int lockoutDurationMinutes = 15;
  static const int permanentLockoutAttempts = 50;

  /// Registra un intento de login
  ///
  /// DISPONIBILIDAD: Previene ataques de fuerza bruta
  static void recordLoginAttempt(String username) {
    final now = DateTime.now();

    if (!_loginAttempts.containsKey(username)) {
      _loginAttempts[username] = [];
    }

    _loginAttempts[username]!.add(now);

    // Limpia intentos antiguos (más de 1 hora)
    _loginAttempts[username]!.removeWhere(
      (attempt) => now.difference(attempt).inHours >= 1,
    );
  }

  /// Verifica si se permite un intento de login
  ///
  /// Returns RateLimitResult con información del límite
  static RateLimitResult canAttemptLogin(String username) {
    final now = DateTime.now();

    // Verifica si la cuenta está bloqueada
    if (_accountLockouts.containsKey(username)) {
      final lockoutTime = _accountLockouts[username]!;
      final minutesRemaining = lockoutDurationMinutes -
          now.difference(lockoutTime).inMinutes;

      if (minutesRemaining > 0) {
        return RateLimitResult(
          allowed: false,
          reason: 'Cuenta bloqueada temporalmente',
          remainingAttempts: 0,
          waitTimeSeconds: minutesRemaining * 60,
          isLocked: true,
        );
      } else {
        // Desbloquea la cuenta
        _accountLockouts.remove(username);
        _loginAttempts[username]?.clear();
      }
    }

    // Obtiene intentos recientes
    final attempts = _loginAttempts[username] ?? [];

    // Verifica límite por minuto
    final attemptsLastMinute = attempts
        .where((attempt) => now.difference(attempt).inMinutes < 1)
        .length;

    if (attemptsLastMinute >= maxAttemptsPerMinute) {
      return RateLimitResult(
        allowed: false,
        reason: 'Demasiados intentos en poco tiempo',
        remainingAttempts: 0,
        waitTimeSeconds: 60,
        isLocked: false,
      );
    }

    // Verifica límite por hora
    final attemptsLastHour = attempts.length;

    if (attemptsLastHour >= maxAttemptsPerHour) {
      // Bloquea la cuenta temporalmente
      _accountLockouts[username] = now;

      return RateLimitResult(
        allowed: false,
        reason: 'Demasiados intentos fallidos. Cuenta bloqueada temporalmente',
        remainingAttempts: 0,
        waitTimeSeconds: lockoutDurationMinutes * 60,
        isLocked: true,
      );
    }

    // Verifica si se debe aplicar bloqueo permanente
    if (attemptsLastHour >= permanentLockoutAttempts) {
      return RateLimitResult(
        allowed: false,
        reason: 'Cuenta bloqueada. Contacte al administrador',
        remainingAttempts: 0,
        waitTimeSeconds: -1, // Permanente
        isLocked: true,
        isPermanent: true,
      );
    }

    // Calcula intentos restantes
    final remainingMinute = maxAttemptsPerMinute - attemptsLastMinute;
    final remainingHour = maxAttemptsPerHour - attemptsLastHour;

    return RateLimitResult(
      allowed: true,
      reason: 'Permitido',
      remainingAttempts: remainingMinute < remainingHour
          ? remainingMinute
          : remainingHour,
      waitTimeSeconds: 0,
      isLocked: false,
    );
  }

  /// Limpia los intentos después de un login exitoso
  static void clearLoginAttempts(String username) {
    _loginAttempts.remove(username);
    _accountLockouts.remove(username);
  }

  /// Bloquea una cuenta manualmente (por admin)
  static void lockAccount(String username, {int durationMinutes = 60}) {
    _accountLockouts[username] = DateTime.now();
  }

  /// Desbloquea una cuenta manualmente (por admin)
  static void unlockAccount(String username) {
    _accountLockouts.remove(username);
    _loginAttempts.remove(username);
  }

  /// Obtiene estadísticas de intentos de login
  static LoginAttemptStats getStats(String username) {
    final attempts = _loginAttempts[username] ?? [];
    final now = DateTime.now();

    final lastMinute = attempts
        .where((a) => now.difference(a).inMinutes < 1)
        .length;
    final lastHour = attempts.length;
    final isLocked = _accountLockouts.containsKey(username);

    DateTime? lockoutTime;
    int? minutesUntilUnlock;

    if (isLocked) {
      lockoutTime = _accountLockouts[username];
      final elapsed = now.difference(lockoutTime!).inMinutes;
      minutesUntilUnlock = lockoutDurationMinutes - elapsed;
      if (minutesUntilUnlock < 0) minutesUntilUnlock = 0;
    }

    return LoginAttemptStats(
      totalAttempts: lastHour,
      attemptsLastMinute: lastMinute,
      attemptsLastHour: lastHour,
      isLocked: isLocked,
      lockoutTime: lockoutTime,
      minutesUntilUnlock: minutesUntilUnlock,
    );
  }

  /// Implementa exponential backoff para intentos fallidos
  ///
  /// Incrementa el tiempo de espera con cada intento fallido
  static int calculateBackoffSeconds(int attemptNumber) {
    if (attemptNumber <= 3) return 0;
    if (attemptNumber <= 5) return 5;
    if (attemptNumber <= 10) return 30;
    if (attemptNumber <= 15) return 120;
    return 300; // 5 minutos
  }

  /// Limpia todos los datos (útil para testing)
  static void clearAll() {
    _loginAttempts.clear();
    _accountLockouts.clear();
  }

  /// Obtiene todas las cuentas bloqueadas (para admin)
  static List<String> getLockedAccounts() {
    return _accountLockouts.keys.toList();
  }
}

/// Resultado de verificación de rate limit
class RateLimitResult {
  final bool allowed;
  final String reason;
  final int remainingAttempts;
  final int waitTimeSeconds; // -1 para permanente
  final bool isLocked;
  final bool isPermanent;

  RateLimitResult({
    required this.allowed,
    required this.reason,
    required this.remainingAttempts,
    required this.waitTimeSeconds,
    required this.isLocked,
    this.isPermanent = false,
  });

  String get userFriendlyMessage {
    if (isPermanent) {
      return 'Tu cuenta ha sido bloqueada permanentemente por razones de seguridad. '
          'Por favor contacta al administrador.';
    }

    if (isLocked && waitTimeSeconds > 0) {
      final minutes = (waitTimeSeconds / 60).ceil();
      return 'Cuenta bloqueada temporalmente por seguridad. '
          'Intenta nuevamente en $minutes minutos.';
    }

    if (!allowed && waitTimeSeconds > 0) {
      return 'Demasiados intentos. Espera $waitTimeSeconds segundos antes de intentar nuevamente.';
    }

    return reason;
  }
}

/// Estadísticas de intentos de login
class LoginAttemptStats {
  final int totalAttempts;
  final int attemptsLastMinute;
  final int attemptsLastHour;
  final bool isLocked;
  final DateTime? lockoutTime;
  final int? minutesUntilUnlock;

  LoginAttemptStats({
    required this.totalAttempts,
    required this.attemptsLastMinute,
    required this.attemptsLastHour,
    required this.isLocked,
    this.lockoutTime,
    this.minutesUntilUnlock,
  });
}
