// Cálculos del cobro: sin widgets, sin persistencia y sin red.
// Mantiene los céntimos en enteros para evitar errores de redondeo.
import 'package:pos_pro/features/cash/repositories/cash_repository.dart' show cashInput;

int? checkoutDiscount(int subtotal, String input, {required bool percent}) {
  if (subtotal <= 0) return null;
  final value = cashInput(input.trim().isEmpty ? '0' : input);
  if (value == null) return null;
  if (percent && value > 10000) return null;
  final discount = percent ? (subtotal * value / 10000).round() : value;
  return discount < subtotal ? discount : null;
}

/// Rechaza textos inválidos, montos negativos y métodos duplicados.
Map<String, int>? mixedAmounts(Map<String, String> inputs) {
  final result = <String, int>{};
  for (final e in inputs.entries) {
    final amount = cashInput(e.value.trim().isEmpty ? '0' : e.value);
    if (amount == null) return null;
    if (amount > 0) result[e.key] = amount;
  }
  return result;
}

int amountSum(Map<String, int> payments) =>
    payments.values.fold(0, (a, b) => a + b);

int remainingFor(int total, Map<String, int> payments, String method) =>
    total - amountSum(payments) + (payments[method] ?? 0);

/// Sencillo que falta en la caja para dar el vuelto. El billete recién recibido
/// no cuenta: con él mismo no se puede dar cambio.
int missingChange({required int received, required int due, required int inBox}) {
  final change = received - due;
  final available = inBox < 0 ? 0 : inBox;
  return change > available ? change - available : 0;
}
