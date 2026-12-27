// GUÍA DE MANTENIMIENTO: Archivo de apoyo: revisa sus declaraciones públicas y las importaciones para identificar sus consumidores.
import 'package:pos_pro/data/store.dart';

/// Describe un campo de formulario: etiqueta, tipo, opciones y obligatoriedad.
class F {
  final String key, label, type;
  final List<String>? options;
  final bool optional;
  const F(
    this.key,
    this.label, {
    this.type = 'text',
    this.options,
    this.optional = false,
  });
}

const nameField = F('name', 'Nombre');
const noteField = F('note', 'Observaciones', optional: true);
const stateField = F('status', 'Estado', options: ['Activo', 'Inactivo']);
const amountField = F('amount', 'Importe (S/)', type: 'money');

/// Valida campos según su tipo antes de aceptar el formulario.
String? validateField(F f, String v, Data d) {
  if (v.isEmpty) return f.optional ? null : 'Completa este campo';
  if (f.type == 'money') {
    if (!RegExp(r'^\d{1,8}([.,]\d{1,2})?$').hasMatch(v)) return 'Importe con hasta 2 decimales';
    // Un abono ya está limitado por la deuda.
    if (f.key != 'amount' && cents(v) > maxMoney) return 'Máximo ${money(maxMoney)}';
  }
  if (f.type == 'quantity' && !quantityPattern.hasMatch(v)) {
    return 'Máximo 999999, con hasta 3 decimales';
  }
  if (f.type == 'email' && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
    return 'Correo inválido';
  }
  if ((f.key == 'ruc' || f.key == 'document' && d['docType'] == 'RUC') &&
      !RegExp(r'^\d{11}$').hasMatch(v)) {
    return 'Ingresa 11 dígitos';
  }
  if (f.key == 'document' &&
      d['docType'] == 'DNI' &&
      !RegExp(r'^\d{8}$').hasMatch(v)) {
    return 'Ingresa 8 dígitos';
  }
  return null;
}
