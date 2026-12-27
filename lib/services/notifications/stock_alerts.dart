// Avisos del celular cuando un producto se agota, baja de su mínimo o vence.
// Son locales: no usan Internet ni servidor. Solo Android.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/data/store.dart';

const _channel = MethodChannel('cajazo/notify');

/// Producto y motivo de cada alerta que merece un aviso. "Exceso" no cuenta.
Map<String, (String, String)> stockWarnings(Shop shop) => {
  for (final p in shop.rows('products'))
    if (p['archived'] != true && shop.warning(p).replaceAll('Exceso', '').replaceAll(' · ', '').isNotEmpty)
      '${p['sku']}': ('${p['name']}', shop.warning(p)),
};

/// Texto del aviso: detalla uno o resume varios.
(String, String) stockMessage(List<(String, String)> items) => items.length == 1
    ? (items.first.$1, items.first.$2)
    : ('${items.length} productos por revisar',
        '${items.take(5).map((i) => '${i.$1}: ${i.$2}').join('\n')}'
        '${items.length > 5 ? '\ny ${items.length - 5} más' : ''}');

/// Recuerda lo ya avisado: cada producto se notifica una vez por cambio.
class StockAlerts {
  final Shop shop;
  Map<String, (String, String)> _known;
  StockAlerts(this.shop) : _known = stockWarnings(shop) {
    _remember();
  }

  void check() {
    final now = stockWarnings(shop);
    final fresh = [
      for (final e in now.entries) if (_known[e.key]?.$2 != e.value.$2) e.value,
    ];
    _known = now;
    _remember();
    if (fresh.isEmpty || shop.data['stockNotices'] == false) return;
    _show(stockMessage(fresh));
  }

  (String, String)? _saved;

  /// Deja anotado el resumen que Android mostrará en la mañana con la app cerrada.
  void _remember() {
    final message = shop.data['stockNotices'] == false || _known.isEmpty
        ? ('', '') : stockMessage(_known.values.toList());
    if (message == _saved) return;
    _saved = message;
    _send('remember', message);
  }

  Future<void> _show((String, String) message) => _send('show', message);

  Future<void> _send(String method, (String, String) message) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>(method, {'title': message.$1, 'body': message.$2});
    } catch (_) { /* Un aviso que falla nunca interrumpe una venta. */ }
  }
}
