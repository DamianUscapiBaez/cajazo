/// Un plan en venta, tal como se publicó en el panel de Runia.
class RuniaPlan {
  final String code, name, currency;

  /// Precio en céntimos.
  final int price;

  /// `once`, `monthly` o `yearly`.
  final String cycle;
  final int devices;

  /// Lo que incluye, ya listo para mostrar.
  final List<String> features;
  const RuniaPlan({required this.code, required this.name, required this.price,
    this.currency = 'PEN', this.cycle = 'monthly', this.devices = 1, this.features = const []});

  /// Nulo si le falta algo: un plan mal escrito no debe tapar a los demás.
  static RuniaPlan? parse(Object? data) => switch (data) {
    {'code': final String code, 'name': final String name, 'price_minor': final int price,
      'currency': final String currency, 'cycle': final String cycle, 'devices': final int devices} =>
      RuniaPlan(code: code, name: name, price: price, currency: currency, cycle: cycle, devices: devices,
        features: [if (data['features'] case final List list) ...list.whereType<String>()]),
    _ => null,
  };
}
