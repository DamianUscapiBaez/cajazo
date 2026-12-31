// Avisos del celular cuando un producto se agota, baja de su mínimo o vence.
// Son locales: no usan Internet ni servidor. Solo Android.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/data/store.dart';

const _channel = MethodChannel('cajita/notify');

/// Un producto que necesita atención.
class StockNotice {
  final String sku, name, reason, unit, image;
  final num stock, min;
  const StockNotice({required this.sku, required this.name, required this.reason,
    this.unit = '', this.image = '', this.stock = 0, this.min = 0});

  bool get soldOut => stock <= 0;
  bool get low => reason.contains('Stock bajo');
  String _amount(num n) =>
      unit.isEmpty || unit == 'Unidad' ? qty(n) : '${qty(n)} ${unit.toLowerCase()}';

  String get title => soldOut ? 'Se agotó $name'
      : low ? 'Queda poco: $name' : 'Revisa $name';

  String get detail {
    final others = reason.split(' · ')
        .where((r) => !const ['Agotado', 'Stock bajo', 'Exceso'].contains(r)).join('. ');
    final main = soldOut ? 'Ya no tienes para vender. Repón cuanto antes.'
        : low ? 'Te quedan ${_amount(stock)} y tu mínimo es ${_amount(min)}.' : '';
    return [main, if (others.isNotEmpty) '$others.'].where((t) => t.isNotEmpty).join(' ');
  }

  /// Línea corta para la lista de varios productos.
  String get line => soldOut ? '$name: agotado'
      : low ? '$name: quedan ${_amount(stock)}' : '$name: ${reason.toLowerCase()}';
}

/// Alertas que merecen un aviso. "Exceso" no cuenta.
Map<String, StockNotice> stockWarnings(Shop shop) => {
  for (final p in shop.rows('products'))
    if (p['archived'] != true &&
        shop.warning(p).replaceAll('Exceso', '').replaceAll(' · ', '').isNotEmpty)
      '${p['sku']}': StockNotice(sku: '${p['sku']}', name: productDisplayName(p),
        reason: shop.warning(p), unit: '${p['unit'] ?? ''}', image: '${p['image'] ?? ''}',
        stock: number(p['stock']), min: number(p['min'])),
};

/// Título y texto: detalla uno o resume varios, primero los agotados.
(String, String) stockMessage(List<StockNotice> items) {
  if (items.length == 1) return (items.first.title, items.first.detail);
  final sorted = [...items.where((i) => i.soldOut), ...items.where((i) => !i.soldOut)];
  return ('${items.length} productos por reponer o revisar',
    '${sorted.take(5).map((i) => i.line).join('\n')}'
    '${sorted.length > 5 ? '\ny ${sorted.length - 5} más' : ''}');
}

/// Recuerda lo ya avisado: cada producto se notifica una vez por cambio.
class StockAlerts {
  final Shop shop;

  /// Lo que la persona tocó en el aviso: un código para reponer, o vacío para
  /// abrir el inventario.
  final void Function(String sku) onOpen;
  Map<String, StockNotice> _known;
  StockAlerts(this.shop, this.onOpen) : _known = stockWarnings(shop) {
    _remember();
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') onOpen('${call.arguments ?? ''}');
    });
    _openedFromNotice();
  }

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// La app estaba cerrada y se abrió desde un aviso.
  Future<void> _openedFromNotice() async {
    try {
      final target = await _channel.invokeMethod<String>('target');
      if (target != null) onOpen(target);
    } catch (_) { /* Sin aviso pendiente. */ }
  }

  void check() {
    final now = stockWarnings(shop);
    final fresh = [
      for (final e in now.entries) if (_known[e.key]?.reason != e.value.reason) e.value,
    ];
    _known = now;
    _remember();
    if (fresh.isEmpty || shop.data['stockNotices'] == false) return;
    _show(fresh);
  }

  (String, String)? _saved;

  /// Deja anotado el resumen que Android mostrará en la mañana con la app cerrada.
  void _remember() {
    final message = shop.data['stockNotices'] == false || _known.isEmpty
        ? ('', '') : stockMessage(_known.values.toList());
    if (message == _saved) return;
    _saved = message;
    _send('remember', {'title': message.$1, 'body': message.$2});
  }

  Future<void> _show(List<StockNotice> items) {
    final (title, body) = stockMessage(items);
    final one = items.length == 1 ? items.first : null;
    Uint8List? photo;
    if (one != null && one.image.isNotEmpty) {
      try { photo = base64Decode(one.image.split(',').last); } on FormatException { photo = null; }
    }
    return _send('show', {'title': title, 'body': body, 'sku': one?.sku ?? '', 'photo': photo});
  }

  Future<void> _send(String method, Map<String, Object?> message) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(method, message);
    } catch (_) { /* Un aviso que falla nunca interrumpe una venta. */ }
  }
}
