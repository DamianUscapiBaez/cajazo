import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';

import 'pending_payments.dart';

/// Todos los pagos que llegaron para un método. Nunca elige solo: dos personas
/// pueden pagar a la vez, así que quien cobra dice cuál es de este cliente.
class PaymentArrivals extends StatelessWidget {
  final int due;
  final PaymentNotice? picked;
  final List<PaymentNotice> payments;
  final ValueChanged<PaymentNotice>? onPick;
  final VoidCallback? onUndo;
  const PaymentArrivals({super.key, required this.due, this.picked,
    this.payments = const [], this.onPick, this.onUndo});

  String _when(PaymentNotice p) => [
    paymentAge(p), if (p.code.isNotEmpty) 'código ${p.code}',
  ].join(', ');

  Widget _row(BuildContext context, PaymentNotice p, {required bool strong,
      required IconData icon, required String note, Widget? action}) {
    final c = Theme.of(context).colorScheme;
    final ink = strong ? c.onPrimaryContainer : c.onSurface;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.md),
        color: strong ? c.primaryContainer : c.surfaceContainerHigh),
      child: Row(children: [
        Icon(icon, color: ink),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(paymentTitle(p), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
          Text(note, style: TextStyle(color: ink)),
        ])),
        if (action != null) action,
      ]));
  }

  @override
  Widget build(BuildContext context) {
    final done = picked;
    if (done != null) {
      final extra = done.cents - due;
      return _row(context, done, strong: true, icon: Icons.check_circle_rounded,
        note: extra > 0 ? 'Dale ${money(extra)} de vuelto en efectivo.' : _when(done),
        action: TextButton(onPressed: onUndo, child: const Text('Cambiar')));
    }
    if (payments.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('¿Cuál es el pago de este cliente?', style: Theme.of(context).textTheme.titleSmall),
      for (final p in payments.take(6))
        _row(context, p, strong: p.cents == due, icon: Icons.payments_outlined,
          note: p.cents == due ? _when(p)
              : p.cents > due ? '${money(p.cents - due)} de más. ${_when(p)}'
              : 'Faltan ${money(due - p.cents)}. ${_when(p)}',
          action: p.cents < due ? null : TextButton(
            onPressed: onPick == null ? null : () => onPick!(p),
            child: Text(p.cents == due ? 'Es este' : 'Dar vuelto'))),
    ]));
  }
}
