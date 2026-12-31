// Mensajes listos para WhatsApp. La app solo lo abre con el texto escrito: la
// persona lo revisa y lo envía. No se manda nada solo ni pasa por un servidor.
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/data/store.dart';

/// Un mensaje con más productos no se lee; el detalle completo va en el PDF.
const _maxLines = 25;

/// Número con código de país, o nulo si no sirve. Nueve dígitos son del Perú.
String? whatsappNumber(Object? phone) {
  final digits = '${phone ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 9) return digits.startsWith('9') ? '51$digits' : null;
  return digits.length >= 10 && digits.length <= 15 && !digits.startsWith('0') ? digits : null;
}

/// Teléfono guardado de un cliente o proveedor.
String? contactPhone(Shop shop, Object? name, {String kind = 'customers'}) {
  for (final row in shop.rows(kind)) {
    if (row['name'] == name) return whatsappNumber(row['phone']);
  }
  return null;
}

/// Sin número, WhatsApp deja elegir a quién enviarlo.
Uri whatsappUri(String text, [String? number]) =>
    Uri.parse('https://wa.me/${number ?? ''}?text=${Uri.encodeComponent(text)}');

Future<bool> openWhatsapp(String text, [String? number]) =>
    launchUrl(whatsappUri(text, number), mode: LaunchMode.externalApplication);

String _day(Object? at) {
  final d = DateTime.tryParse('${at ?? ''}');
  String two(int n) => '$n'.padLeft(2, '0');
  return d == null ? '${at ?? ''}' : '${two(d.day)}/${two(d.month)}/${d.year}';
}

String _business(Object? company) {
  final name = '${(company is Map ? company['name'] : null) ?? ''}'.trim();
  return name.isEmpty ? 'Mi negocio' : name;
}

List<String> _products(Object? lines) {
  final rows = (lines as List? ?? const []).cast<Map>();
  return [
    for (final l in rows.take(_maxLines))
      '• ${qty(number(l['qty']))} × ${l['name']}: ${money(number(l['amount']))}',
    if (rows.length > _maxLines) '• y ${rows.length - _maxLines} productos más',
  ];
}

/// Recordatorio amable. [sales]: los créditos con saldo de un mismo cliente.
String debtMessage(Object? company, Object? customer, List<Data> sales) {
  final due = [for (final v in sales) if (number(v['balance']) > 0) v]
    ..sort((a, b) => '${a['at']}'.compareTo('${b['at']}'));
  final total = due.fold<num>(0, (sum, v) => sum + number(v['balance']));
  return [
    'Hola $customer, te saluda *${_business(company)}*.',
    '',
    'Te recordamos que tienes un saldo pendiente de *${money(total)}*.',
    if (due.length > 1) ...[
      for (final v in due.take(_maxLines)) '• Compra del ${_day(v['at'])}: ${money(number(v['balance']))}',
      if (due.length > _maxLines) '• y ${due.length - _maxLines} compras más',
    ] else if (due.isNotEmpty) 'Es por tu compra del ${_day(due.first['at'])}.',
    '',
    'Cuando puedas, avísanos para coordinar el pago. ¡Gracias!',
  ].join('\n');
}

String saleMessage(Data sale) {
  final credit = isCreditSale(sale);
  return [
    '*${_business(sale['company'])}*',
    '${credit ? 'Crédito CR-' : 'Venta #'}${sale['id']} del ${_day(sale['at'])}',
    '',
    ..._products(sale['lines']),
    if (number(sale['discount']) > 0) 'Descuento: ${money(number(sale['discount']))}',
    '',
    '*Total: ${money(number(sale['total']))}*',
    if (number(sale['balance']) > 0) 'Saldo pendiente: ${money(number(sale['balance']))}',
    '',
    '¡Gracias por tu compra!',
    '_Recibo interno, no es comprobante electrónico._',
  ].join('\n');
}

String quoteMessage(Data quote) {
  final valid = '${quote['valid'] ?? ''}', customer = '${quote['customer'] ?? ''}';
  return [
    'Hola${customer.isEmpty || customer == 'Público general' ? '' : ' $customer'}, '
        'te enviamos la cotización de *${_business(quote['company'])}*:',
    '',
    ..._products(quote['lines']),
    if (number(quote['discount']) > 0) 'Descuento: ${money(number(quote['discount']))}',
    '',
    '*Total: ${money(number(quote['total']))}*',
    if (valid.isNotEmpty) 'Precio válido hasta el ${_day(valid)}.',
  ].join('\n');
}

/// Productos con stock bajo que se compraron por última vez a [supplier].
List<Data> lowStockFrom(Shop shop, Object? supplier) {
  final last = <String, String>{};
  // El historial va de lo más nuevo a lo más antiguo.
  for (final move in shop.rows('log')) {
    final from = '${move['supplier'] ?? ''}'.trim();
    if (from.isNotEmpty && number(move['delta']) > 0) last.putIfAbsent('${move['sku']}', () => from);
  }
  return [
    for (final p in shop.rows('products'))
      if (last['${p['sku']}'] == '$supplier' && number(p['stock']) <= number(p['min'])) p,
  ];
}

/// No sugiere cantidades: las escribe quien compra.
String orderMessage(Object? company, Object? supplier, List<Data> products) => [
  'Hola $supplier, te saluda *${_business(company)}*. Quisiera hacer un pedido de:',
  '',
  for (final p in products.take(_maxLines * 2)) '• ${productDisplayName(p)}: ',
  if (products.length > _maxLines * 2) '• y ${products.length - _maxLines * 2} productos más',
  '',
  '¿Me confirmas precio y día de entrega? Gracias.',
].join('\n');
