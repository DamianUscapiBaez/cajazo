/// En qué situación está la licencia de este equipo.
enum RuniaStatus {
  /// Todavía no empezó la prueba ni puso una clave.
  none,
  trial,
  active,

  /// Terminó la prueba o el período pagado.
  expired,

  /// Pasó demasiados días sin Internet: basta conectarse una vez.
  offline,

  /// Runia la desactivó.
  blocked,
}

class RuniaLicense {
  final RuniaStatus status;
  final bool trial;
  final String? id, plan;

  /// Fin de la prueba o del período pagado. Nulo si no vence.
  final DateTime? expiresAt;

  /// Hasta cuándo puede trabajar sin conectarse.
  final DateTime? checkBefore;

  /// Equipos que admite la licencia.
  final int devices;
  final Map<String, dynamic> features;
  final DateTime _now;

  const RuniaLicense._(this.status, this._now, {this.trial = false, this.id, this.plan,
    this.expiresAt, this.checkBefore, this.devices = 0, this.features = const {}});

  /// Sin licencia guardada.
  factory RuniaLicense.none(DateTime now) => RuniaLicense._(RuniaStatus.none, now);

  /// A partir de un permiso cuya firma ya se comprobó.
  factory RuniaLicense.fromClaims(Map<String, dynamic> claims, DateTime now) {
    DateTime? time(String key) => claims[key] is int
        ? DateTime.fromMillisecondsSinceEpoch((claims[key] as int) * 1000) : null;
    final ends = time('license_expires_at'), check = time('exp');
    final trial = claims['trial'] == true;
    final over = claims['status'] == 'expired' || (ends != null && !now.isBefore(ends));
    final status = claims['status'] == 'suspended' ? RuniaStatus.blocked
        : over ? RuniaStatus.expired
        : check == null || !now.isBefore(check) ? RuniaStatus.offline
        : trial ? RuniaStatus.trial : RuniaStatus.active;
    return RuniaLicense._(status, now, trial: trial, id: claims['sub'] as String?,
      plan: claims['plan'] as String?, expiresAt: ends, checkBefore: check,
      devices: claims['max_installations'] as int? ?? 1,
      features: Map<String, dynamic>.from(claims['entitlements'] as Map? ?? const {}));
  }

  /// Puede vender. Lo demás (ver, exportar) nunca se bloquea.
  bool get canOperate => status == RuniaStatus.trial || status == RuniaStatus.active;

  /// Días que quedan, contando el actual: el último día devuelve 1. Nulo si no vence.
  int? get daysLeft {
    final end = expiresAt;
    if (end == null) return null;
    final left = end.difference(_now);
    return left.isNegative || left == Duration.zero ? 0
        : (left.inSeconds / Duration.secondsPerDay).ceil();
  }
}
