/// Un equipo que ocupa un lugar en el plan.
class RuniaDevice {
  final String id, label;
  final DateTime? lastSeen;
  const RuniaDevice(this.id, this.label, this.lastSeen);

  static RuniaDevice? parse(Object? data) => switch (data) {
    {'id': final String id, 'label': final String label} => RuniaDevice(id, label,
        data['last_seen'] is int ? DateTime.fromMillisecondsSinceEpoch((data['last_seen'] as int) * 1000) : null),
    _ => null,
  };
}
