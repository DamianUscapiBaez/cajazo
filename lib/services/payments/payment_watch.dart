// Avisa dentro de Cajita cuando llega un Yape o Plin, en cualquier pantalla.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

class PaymentWatch extends ChangeNotifier {
  final void Function(List<PaymentNotice> fresh) onArrive;
  final Future<List<PaymentNotice>> Function() source;
  PaymentWatch(this.onArrive, {this.source = PaymentNotices.recent});

  /// Pagos que todavía no se usaron en una venta, del más nuevo al más antiguo.
  List<PaymentNotice> pending = const [];
  Set<String>? _seen;
  Timer? _timer;
  bool _asking = false, _closed = false;

  /// Solo busca si este celular lee avisos o hay una cuenta que los reciba.
  Future<void> start() async {
    final on = cloudUser != null || (await PaymentNotices.status()).granted;
    if (_closed) return;
    stop();
    if (!on) return;
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => check());
    unawaited(check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> check() async {
    if (_asking || _closed) return;
    _asking = true;
    try {
      final found = await source()..sort((a, b) => b.at.compareTo(a.at));
      if (_closed) return;
      final ids = {for (final p in found) p.id};
      // Al abrir la app solo cuenta lo pendiente; avisa lo que llegue después.
      final fresh = _seen == null ? const <PaymentNotice>[]
          : [for (final p in found) if (!_seen!.contains(p.id)) p];
      _seen = {...?_seen, ...ids};
      final changed = !setEquals(ids, {for (final p in pending) p.id});
      pending = found;
      if (changed) notifyListeners();
      if (fresh.isNotEmpty && !PaymentNotices.checkoutOpen) onArrive(fresh);
    } finally {
      _asking = false;
    }
  }

  /// Quita uno que no es de una venta, como un yapeo personal.
  Future<void> discard(String id) async {
    pending = [for (final p in pending) if (p.id != id) p];
    notifyListeners();
    await PaymentNotices.use([id]);
  }

  @override
  void dispose() {
    _closed = true;
    stop();
    super.dispose();
  }
}
