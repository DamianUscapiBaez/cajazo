// Reglas comerciales propuestas. No representan una licencia concedida.
enum PlanId { free, local, cloudMonthly, cloudAnnual }

/// Un límite nulo significa que el plan no impone ese límite comercial.
/// La capacidad del dispositivo y del servidor sigue siendo finita.
class PlanDefinition {
  final PlanId id;
  final String name;
  final int priceInCents;
  final String billing;
  final int? dailySales, products, dailyWebOrders, devices;
  final bool cloud;

  const PlanDefinition({
    required this.id,
    required this.name,
    required this.priceInCents,
    required this.billing,
    this.dailySales,
    this.products,
    this.dailyWebOrders,
    this.devices,
    this.cloud = false,
  });

  bool allowsSale(int current) =>
      dailySales == null || current < dailySales!;
  bool allowsProduct(int current) =>
      products == null || current < products!;
  bool allowsWebOrder(int current) =>
      dailyWebOrders == null || current < dailyWebOrders!;
  bool allowsNewDevice(int active) => devices == null || active < devices!;
}

/// Catálogo provisional; el precio y los derechos definitivos vendrán de Runia.
const plans = [
  PlanDefinition(id: PlanId.free, name: 'Gratis', priceInCents: 0,
    billing: 'Sin suscripción', dailySales: 5, products: 10,
    dailyWebOrders: 5, devices: 1),
  PlanDefinition(id: PlanId.local, name: 'Local', priceInCents: 2900,
    billing: 'Pago único', devices: 1, dailyWebOrders: 0),
  PlanDefinition(id: PlanId.cloudMonthly, name: 'Nube mensual',
    priceInCents: 1500, billing: 'Por mes', products: 200, cloud: true),
  PlanDefinition(id: PlanId.cloudAnnual, name: 'Nube anual',
    priceInCents: 14900, billing: 'Por año', cloud: true),
];

class PlanUsage {
  final int salesToday, activeProducts;
  const PlanUsage({required this.salesToday, required this.activeProducts});
}
