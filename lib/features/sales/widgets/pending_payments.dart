import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/payments/payment_watch.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

String paymentTitle(PaymentNotice p) =>
    '${money(p.cents)}${p.sender.isEmpty ? '' : ' de ${p.sender}'}';

/// Cuánto pasó, en palabras: "Hace un momento", "Hace 5 min", "Hace 2 h".
String paymentAge(PaymentNotice p) {
  final minutes = DateTime.now().difference(p.at).inMinutes;
  return minutes < 1 ? 'Hace un momento'
      : minutes < 60 ? 'Hace $minutes min' : 'Hace ${minutes ~/ 60} h';
}

/// Texto del aviso cuando llega uno o varios pagos.
String arrivalMessage(List<PaymentNotice> fresh) => fresh.length == 1
    ? 'Llegó ${paymentTitle(fresh.first)} por ${fresh.first.app == 'yape' ? 'Yape' : 'Plin'}'
    : 'Llegaron ${fresh.length} pagos, ${money(fresh.fold<int>(0, (a, p) => a + p.cents))} en total';

/// Acceso en Alertas. No ocupa espacio si no hay nada pendiente.
class PendingPaymentsTile extends StatelessWidget {
  final PaymentWatch watch;
  const PendingPaymentsTile({super.key, required this.watch});
  @override
  Widget build(BuildContext context) => watch.pending.isEmpty ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Card(
          margin: EdgeInsets.zero, child: ListTile(
            leading: const ToneIcon(Icons.payments_outlined),
            title: Text(plural(watch.pending.length, 'pago sin cobrar', 'pagos sin cobrar')),
            subtitle: const Text('Llegaron por Yape o Plin'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showPendingPayments(context, watch))));
}

Future<void> showPendingPayments(BuildContext context, PaymentWatch watch) =>
    adaptiveModal<void>(context, ListenableBuilder(listenable: watch, builder: (ctx, _) {
      final theme = Theme.of(ctx);
      return SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pagos sin cobrar', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('Al cobrar con Yape o Plin eliges cuál es de tu cliente. Quita los que no sean de una venta.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        if (watch.pending.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('No hay pagos pendientes.', textAlign: TextAlign.center)),
        for (final p in watch.pending) ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(paymentTitle(p), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([p.app == 'yape' ? 'Yape' : 'Plin', paymentAge(p).toLowerCase(),
            if (p.code.isNotEmpty) 'código ${p.code}'].join(', ')),
          trailing: IconButton(tooltip: 'Quitar', icon: const Icon(Icons.close),
            onPressed: () => watch.discard(p.id))),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
      ]));
    }));
