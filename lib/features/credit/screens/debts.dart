// GUÍA DE MANTENIMIENTO: Interfaz del módulo credit. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Créditos y cuentas por cobrar.
import 'package:flutter/material.dart';

import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/sales/screens/sale_receipt_screen.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/app_card.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

import '../widgets/quote_template_picker.dart';

mixin DebtsModule on WorkspaceState {
  @override
  Widget debtsPage() {
    final sales = s
        .rows('sales')
        .where(isCreditSale)
        .toList();
    final pending = sales.where((v) => number(v['balance']) > 0).toList();
    final receivables = pending.fold<int>(0, (t, v) => t + number(v['balance']).round());
    final receipts = s.rows('receipts');
    // Primero lo que falta cobrar; después lo ya pagado.
    final ordered = [...pending, ...sales.where((v) => number(v['balance']) <= 0)];
    final theme = Theme.of(context);
    return sheet('Por cobrar', [
      tiles([
        StatCard(label: 'Total por cobrar', value: money(receivables),
          detail: plural(pending.length, 'crédito pendiente', 'créditos pendientes'),
          icon: Icons.account_balance_wallet_outlined, tone: IconTone.amber),
        StatCard(label: 'Clientes con deuda',
          value: '${pending.map((v) => v['customer']).toSet().length}',
          detail: plural(sales.length, 'crédito registrado', 'créditos registrados'),
          icon: Icons.people_outline, tone: IconTone.violet),
      ], max: 2),
      if (sales.isEmpty)
        Card(child: CajitaEmpty(icon: Icons.account_balance_wallet_outlined,
          title: 'No hay créditos registrados',
          detail: 'En el punto de venta, elige «A crédito» para registrar una deuda.',
          action: FilledButton.icon(onPressed: () => go(1),
            icon: const Icon(Icons.add), label: const Text('Nuevo crédito'))))
      else
        RecordTable(
          columns: const [
            RecordColumn('N.º', width: 72), RecordColumn('Fecha', flex: 3),
            RecordColumn('Cliente', flex: 4), RecordColumn('Total', end: true),
            RecordColumn('Saldo', end: true), RecordColumn('Estado', width: 116),
            RecordColumn('', width: 168, end: true),
          ],
          compactLayout: (items) => tiles(items, max: 2, min: 340),
          count: ordered.length,
          row: (i) {
            final v = ordered[i];
            return RecordRow(
            onTap: () => _debtDetail(v),
            compact: () => _debtCard(v),
            cells: () => [
              CellText('CR-${v['id']}', strong: true),
              CellText(displayStamp(v['at']), muted: true),
              CellText('${v['customer']}'),
              CellText(money(number(v['total'])), muted: true),
              CellText(money(number(v['balance'])), strong: true),
              _debtState(v),
              number(v['balance']) <= 0 ? const SizedBox.shrink() : Row(
                mainAxisAlignment: MainAxisAlignment.end, children: [
                IconButton(onPressed: () => _remind(v), tooltip: 'Cobrar por WhatsApp',
                  icon: const Icon(Icons.chat_outlined)),
                Flexible(child: OutlinedButton(
                  onPressed: busy ? null : () => _collectDebt(v), child: const Text('Abonar', maxLines: 1))),
              ]),
            ],
          );
          },
        ),
      if (receipts.isNotEmpty) ...[
        section('Abonos recibidos'),
        RecordTable(columns: const [
          RecordColumn('Fecha', flex: 3), RecordColumn('Cliente', flex: 4),
          RecordColumn('Crédito'), RecordColumn('Método'),
          RecordColumn('Abono', end: true),
        ], count: receipts.length, row: (i) {
          final r = receipts[i];
          return RecordRow(cells: () => [
            CellText(displayStamp(r['at']), muted: true), CellText('${r['customer']}'),
            CellText('CR-${r['sale']}', muted: true), CellText('${r['method']}', muted: true),
            CellText(money(number(r['amount'])), strong: true),
          ], compact: () => ListTile(
            leading: const ToneIcon(Icons.payments_outlined, tone: IconTone.aqua),
            title: Text('${r['customer']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('CR-${r['sale']} · ${r['method']}\n${displayStamp(r['at'])}'),
            trailing: Text(money(number(r['amount'])), style: theme.textTheme.titleSmall),
          ));
        }),
      ],
      section('Constancia PDF'),
      panel([
        QuoteTemplatePicker(
          selected: QuoteTemplate.parse(s.data['creditTemplate']),
          accent: colors.primary,
          onChanged: busy ? null : (style) async {
            await save(() => s.data['creditTemplate'] = style.key);
          },
        ),
      ]),
    ], detail: 'Créditos de clientes y sus abonos',
      button: sales.isEmpty ? null : action('Nuevo crédito', Icons.add, () => go(1)));
  }

  void _debtDetail(Data v) => showSaleReceipt(context,
    sale: {...v, 'creditTemplate': s.data['creditTemplate']},
    printer: Map<String, dynamic>.from(s.data['printer']), phone: contactPhone(s, v['customer']));

  /// Recuerda todo lo que debe ese cliente, no solo este crédito.
  Future<void> _remind(Data v) => run(() async {
    final name = v['customer'];
    if (!await openWhatsapp(debtMessage(s.data['company'], name,
        [for (final x in s.rows('sales')) if (x['customer'] == name && isCreditSale(x)) x]), contactPhone(s, name))) {
      toast('No se pudo abrir WhatsApp');
    }
  });

  Widget _debtState(Data v) {
    final paid = number(v['balance']) <= 0;
    final partial = !paid && number(v['balance']) < number(v['total']);
    return StatusPill(paid ? 'Pagado' : partial ? 'Pago parcial' : 'Pendiente',
      tone: paid ? StatusTone.success : partial ? StatusTone.info : StatusTone.warning);
  }

  Widget _debtCard(Data v) {
    final theme = Theme.of(context);
    final balance = number(v['balance']), amount = number(v['total']);
    final paid = balance <= 0;
    return AppCard(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Text('${v['customer']}', maxLines: 1,
            overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium)),
          const SizedBox(width: 8),
          _debtState(v),
        ]),
        Text('CR-${v['id']} · ${displayStamp(v['at'])}',
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 12),
        Text(money(paid ? amount : balance), style: theme.textTheme.headlineSmall),
        Text(paid ? 'Total pagado' : 'Saldo de ${money(amount)}',
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: amount > 0 ? ((amount - balance) / amount).clamp(0.0, 1.0).toDouble() : 0,
          minHeight: 6,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!paid) FilledButton.icon(
            onPressed: busy ? null : () => _collectDebt(v),
            icon: const Icon(Icons.payments_outlined, size: 19),
            label: const Text('Registrar abono')),
          if (!paid) OutlinedButton.icon(
            onPressed: () => _remind(v),
            icon: const Icon(Icons.chat_outlined, size: 19),
            label: const Text('Cobrar por WhatsApp')),
          OutlinedButton.icon(
            onPressed: () => _debtDetail(v),
            icon: const Icon(Icons.description_outlined, size: 19),
            label: const Text('Ver detalle')),
        ]),
      ],
    ));
  }

  Future<void> _collectDebt(Data v) async {
    final boxes = s.names('boxes').where((b) => s.session(b) != null).toList();
    if (boxes.isEmpty) {
      go(8);
      toast('Abre una caja para registrar el abono');
      return;
    }
    final d = await form(
      'Registrar abono',
      [
        F('box', 'Caja', options: boxes),
        F('method', 'Método', options: s.names('payments')),
        amountField,
      ],
      check: (d) => cents(d['amount']) <= 0 || cents(d['amount']) > number(v['balance'])
          ? 'El importe debe ser mayor a cero y no superar el saldo' : null,
    );
    if (d == null) return;
    if (await save(() {
      final current = s.rows('sales').firstWhere((row) => v['syncId'] != null
          ? row['syncId'] == v['syncId'] : row['id'] == v['id']);
      s.collect(current, d['box'], d['method'], cents(d['amount']));
    })) {
      toast('Abono registrado');
    }
  }
}
