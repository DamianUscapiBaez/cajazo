import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';

/// Pagos que llegaron para un método: el elegido, los que calzan con el monto o
/// uno nuevo con otro monto.
class PaymentArrivals extends StatelessWidget {
  final String method;
  final int due;
  final PaymentNotice? picked;
  final List<PaymentNotice> matches, others;
  final ValueChanged<PaymentNotice>? onPick;
  final VoidCallback? onUndo;
  const PaymentArrivals({super.key, required this.method, required this.due, this.picked,
    this.matches = const [], this.others = const [], this.onPick, this.onUndo});

  String _detail(PaymentNotice p) {
    final minutes = DateTime.now().difference(p.at).inMinutes;
    return [
      minutes < 1 ? 'Hace un momento' : 'Hace $minutes min',
      if (p.code.isNotEmpty) 'código ${p.code}',
    ].join(', ');
  }

  String _title(PaymentNotice p) =>
      'Llegó ${money(p.cents)}${p.sender.isEmpty ? '' : ' de ${p.sender}'}';

  Widget _box(BuildContext context, PaymentNotice p, Color fill, Color ink,
      {required IconData icon, String? note, Widget? action}) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Row(children: [
      Icon(icon, color: ink),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_title(p), style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
        Text(note ?? _detail(p), style: TextStyle(color: ink)),
      ])),
      if (action != null) action,
    ]));

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final done = picked;
    if (done != null) {
      return _box(context, done, c.primaryContainer, c.onPrimaryContainer,
        icon: Icons.check_circle_rounded,
        action: TextButton(onPressed: onUndo, child: const Text('No es este')));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in matches.take(3))
        _box(context, p, c.surfaceContainerHigh, c.onSurface, icon: Icons.payments_outlined,
          action: TextButton(onPressed: onPick == null ? null : () => onPick!(p),
            child: const Text('Es este'))),
      if (matches.isEmpty) for (final p in others.take(1))
        _box(context, p, c.errorContainer, c.onErrorContainer, icon: Icons.info_outline,
          note: 'Esperabas ${money(due)} por $method.'),
    ]);
  }
}
