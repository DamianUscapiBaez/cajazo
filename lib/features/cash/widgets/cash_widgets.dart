// Componentes comunes del módulo Caja. Heredan el tema y color de Cajazo.
import 'package:flutter/material.dart';

import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

import '../repositories/cash_repository.dart';

class CashCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget child;
  const CashCard({super.key, required this.title, this.subtitle,
    required this.icon, required this.child});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ToneIcon(icon),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.textTheme.titleMedium),
              if (subtitle != null) Text(subtitle!, style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ])),
          ]),
          const SizedBox(height: 16),
          child,
        ]),
      ),
    );
  }
}

class CashLine extends StatelessWidget {
  final String label, value;
  final bool strong;
  final Color? color;
  const CashLine(this.label, this.value, {super.key, this.strong = false, this.color});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Text(label, style: TextStyle(color: color,
        fontWeight: strong ? FontWeight.w700 : null))),
      const SizedBox(width: 12),
      Expanded(child: Text(value, textAlign: TextAlign.end,
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: strong ? 15 : 14, color: color))),
    ]),
  );
}

class CashMoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled;
  /// Tope en céntimos. Nulo donde el dinero ya existe y solo se cuenta.
  final int? max;
  final VoidCallback onChanged;
  const CashMoneyField({super.key, required this.controller, required this.label,
    required this.onChanged, this.enabled = true, this.max});
  @override
  Widget build(BuildContext context) {
    final amount = cashInput(controller.text);
    final invalid = controller.text.trim().isNotEmpty && amount == null;
    final over = max != null && amount != null && amount > max!;
    return TextField(
      controller: controller, enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: moneyInput,
      decoration: InputDecoration(labelText: label, prefixText: 'S/ ',
        hintText: '0.00', errorMaxLines: 2,
        errorText: over ? 'Máximo ${money(max!)}. Revisa si pusiste ceros de más.'
            : invalid ? 'Importe válido, máximo 2 decimales' : null),
      onChanged: (_) => onChanged(),
    );
  }
}

IconData cashMethodIcon(String method, {bool physical = false, bool card = false}) {
  if (physical) return Icons.payments_outlined;
  if (card) return Icons.credit_card_outlined;
  switch (method.toLowerCase()) {
    case 'yape':
    case 'plin':
      return Icons.smartphone_outlined;
    case 'transferencia':
      return Icons.account_balance_outlined;
    default:
      return Icons.account_balance_wallet_outlined;
  }
}

class CashMetric extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color? accent;
  const CashMetric({super.key, required this.label, required this.value,
    required this.icon, this.accent});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final color = accent ?? c.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: .075),
        borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          accent == null
              ? ToneIcon(icon, size: 30, tone: IconTone.aqua)
              : Icon(icon, size: 20, color: color),
          const SizedBox(width: 7),
          Expanded(child: Text(label, style: t.textTheme.bodySmall?.copyWith(color: accent), maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(value, style: displayType(18, color: color, height: 1.3))),
      ]),
    );
  }
}

/// Responsive grid without fixed card heights; works with larger text or amounts.
class CashGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  const CashGrid({super.key, required this.children, this.minWidth = 132});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
    final n = ((box.maxWidth + 10) / (minWidth + 10)).floor().clamp(1, 3);
    final width = (box.maxWidth - (n - 1) * 10) / n;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final child in children) SizedBox(width: width, child: child),
    ]);
  });
}

String cashValue(Data data, String key) => data[key] == null
    ? 'No disponible' : money(number(data[key]));
