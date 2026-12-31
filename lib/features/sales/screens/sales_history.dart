// Historial comercial: ventas, cotizaciones, créditos y anulaciones.
// Consulta registros; anular y corregir se delegan a Shop dentro de save().
import 'package:flutter/material.dart';

import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';
import 'package:pos_pro/shared/widgets/range_picker.dart';

import 'sale_receipt_screen.dart';

mixin SalesHistoryModule on WorkspaceState {
  String historyPeriod = 'Día';
  String historyType = 'Todas';
  String historyQuery = '';
  DateTimeRange? historyRange;

  /// Cada operación pertenece a un solo tipo.
  String _kind(Data v) => v['historyKind'] == 'Cotizaciones' ? 'Cotizaciones'
      : v['voided'] == true ? 'Anuladas'
      : isCreditSale(v) ? 'Créditos' : 'Ventas';

  DateTime? _historyStart(DateTime today) => switch (historyPeriod) {
    'Día' => today,
    'Semana' => DateTime(today.year, today.month, today.day - today.weekday + 1),
    'Mes' => DateTime(today.year, today.month),
    'Rango' => historyRange?.start,
    _ => null,
  };

  Future<void> _pickHistoryPeriod(String period) async {
    if (period == 'Rango') {
      final range = await pickRange(context, initial: historyRange);
      if (range == null || !mounted) return;
      historyRange = range;
    }
    historyPeriod = period;
    productLimit = 12;
    refresh();
  }

  Widget salesHistory() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = _historyStart(today);
    final last = historyPeriod == 'Rango' ? historyRange?.end ?? today : today;
    final end = DateTime(last.year, last.month, last.day + 1);
    bool inPeriod(Data v) {
      final at = DateTime.tryParse('${v['at']}');
      if (at == null) return start == null;
      return (start == null || !at.isBefore(start)) && at.isBefore(end);
    }

    final needle = historyQuery.trim().toLowerCase();
    final sales = s.rows('sales')
        .where((v) => v['voided'] != true && inPeriod(v)).toList();
    final found = <Data>[
      ...s.rows('sales'),
      for (final q in s.rows('quotes')) {...q, 'historyKind': 'Cotizaciones'},
    ].where((v) => inPeriod(v) &&
        (needle.isEmpty || '${v['id']} ${v['customer']} ${v['lines']} ${v['paymentRefs'] ?? ''}'
            .toLowerCase().contains(needle))).toList();
    bool unchecked(Data v) => v['paymentPending'] == true && v['voided'] != true;
    final waiting = found.where(unchecked).length;
    if (waiting == 0 && historyType == 'Por confirmar') historyType = 'Todas';
    final types = ['Todas', if (waiting > 0) 'Por confirmar', 'Ventas', 'Cotizaciones', 'Créditos', 'Anuladas'];
    final byKind = <String, int>{'Todas': found.length, 'Por confirmar': waiting};
    for (final v in found) {
      byKind.update(_kind(v), (n) => n + 1, ifAbsent: () => 1);
    }
    final rows = found.where((v) => historyType == 'Todas' ||
        (historyType == 'Por confirmar' ? unchecked(v) : _kind(v) == historyType)).toList()
      ..sort((a, b) => '${b['at']}'.compareTo('${a['at']}'));

    int sum(Iterable<dynamic> values) =>
        values.fold<int>(0, (a, x) => a + number(x).round());
    final total = sum(sales.map((v) => v['total']));
    final cost = sum([for (final v in sales)
      for (final l in v['lines'] as List? ?? const []) l['cost']]);
    final collected = sum([for (final v in sales)
          ...(v['payments'] as Map? ?? const {}).values]) +
        sum(s.rows('receipts').where(inPeriod).map((v) => v['amount']));
    final balance = sum(s.rows('sales')
        .where((v) => v['voided'] != true && isCreditSale(v))
        .map((v) => v['balance']));
    final empty = s.rows('sales').isEmpty && s.rows('quotes').isEmpty;

    return sheet('Historial de ventas', [
      FilterBar(
        options: const ['Día', 'Semana', 'Mes', 'Todo', 'Rango'],
        selected: historyPeriod,
        icons: const {'Rango': Icons.calendar_month_outlined},
        labelOf: (v) => v == 'Día' ? 'Hoy'
            : v == 'Rango' && historyPeriod == 'Rango' && historyRange != null
            ? '${displayStamp(historyRange!.start.toIso8601String().substring(0, 10))} – '
              '${displayStamp(historyRange!.end.toIso8601String().substring(0, 10))}'
            : v,
        onSelected: _pickHistoryPeriod,
      ),
      tiles([
        StatCard(label: 'Ventas', value: money(total),
          detail: plural(sales.length, 'operación', 'operaciones'),
          icon: Icons.receipt_long_outlined),
        StatCard(label: 'Cobrado', value: money(collected),
          detail: 'Incluye abonos', icon: Icons.payments_outlined, tone: IconTone.aqua),
        StatCard(label: 'Ganancia bruta', value: money(total - cost),
          detail: 'Venta menos costo', icon: Icons.trending_up_rounded, tone: IconTone.violet),
        StatCard(label: 'Por cobrar', value: money(balance),
          detail: 'Saldo total a la fecha', icon: Icons.account_balance_wallet_outlined,
          tone: IconTone.amber, onTap: () => go(16)),
      ]),
      PageTools(
        search: TextFormField(
          initialValue: historyQuery,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
            hintText: 'Buscar cliente, producto o número'),
          onChanged: (v) {
            historyQuery = v;
            productLimit = 12;
            refresh();
          },
        ),
        filters: FilterBar(
          options: types,
          selected: historyType,
          counts: {for (final v in types) v: byKind[v] ?? 0},
          tones: const {'Por confirmar': StatusTone.warning, 'Ventas': StatusTone.success, 'Cotizaciones': StatusTone.info,
            'Créditos': StatusTone.warning, 'Anuladas': StatusTone.danger},
          onSelected: (v) {
            historyType = v;
            productLimit = 12;
            refresh();
          },
        ),
        note: plural(rows.length, 'resultado'),
        actions: [
          TextButton.icon(onPressed: () => go(11),
            icon: const Icon(Icons.insights, size: 18), label: const Text('Reportes')),
          if (AppFeatures.pdfAvailable)
            TextButton.icon(
              onPressed: rows.isEmpty ? null : () => run(() => shareCommercialHistory(
                Map<String, dynamic>.from(s.data['company']),
                [for (final v in rows) <String, dynamic>{...v, 'historyKind': _kind(v)}],
                '$historyPeriod · $historyType')),
              icon: const Icon(Icons.download, size: 18), label: const Text('PDF')),
        ],
      ),
      if (rows.isEmpty)
        Card(child: CajitaEmpty(
          icon: Icons.receipt_long_outlined,
          title: empty ? 'Todavía no hay ventas' : 'Sin operaciones en este período',
          detail: empty ? 'Aquí aparecerá cada cobro que registres.'
              : 'Cambia el período, el tipo o la búsqueda.',
          action: empty ? FilledButton.icon(onPressed: () => go(1),
            icon: const Icon(Icons.add), label: const Text('Nueva venta')) : null,
        ))
      else
        RecordTable(
          columns: const [
            RecordColumn('N.º', width: 76),
            RecordColumn('Fecha', width: 140),
            RecordColumn('Cliente', flex: 3),
            RecordColumn('Productos', flex: 5),
            RecordColumn('Vendedor'),
            RecordColumn('Pago', width: 150),
            RecordColumn('Total', width: 116, end: true),
          ],
          count: rows.length,
          resetKey: '$historyPeriod|$historyRange|$historyType|$historyQuery',
          row: (i) {
            final v = rows[i];
            return _historyRow(v);
          },
        ),
    ]);
  }

  void _openHistory(Data v) {
    final kind = _kind(v);
    if (kind == 'Cotizaciones') {
      _historyQuote(v);
    } else {
      _openHistorySale(v, kind);
    }
  }

  RecordRow _historyRow(Data v) => RecordRow(
    onTap: () => _openHistory(v),
    compact: () => _historyTile(v),
    cells: () {
      final (_, _, label, status) = _historyLook(v);
      final lines = (v['lines'] as List? ?? const [])
          .map((l) => '${qty(number(l['qty']))} × ${l['name']}').join(', ');
      return [
        CellText(_kind(v) == 'Cotizaciones' ? 'Cotiz.' : '#${v['id']}', strong: true),
        CellText(displayStamp(v['at']), muted: true),
        CellText('${v['customer'] ?? 'Público general'}'),
        CellText(lines, muted: true),
        CellText('${v['seller'] ?? '—'}', muted: true),
        label.isEmpty ? const SizedBox.shrink() : StatusPill(label, tone: status),
        CellText(money(number(v['total'])), strong: true),
      ];
    },
  );

  /// Icono, color y texto de cada tipo de operación.
  (IconData, IconTone, String, StatusTone) _historyLook(Data v) {
    final kind = _kind(v);
    final pending = number(v['balance']) > 0;
    return switch (kind) {
      'Cotizaciones' => (Icons.request_quote_outlined, IconTone.violet,
        '${v['status']}', v['status'] == 'Pendiente' ? StatusTone.warning : StatusTone.neutral),
      'Créditos' => (Icons.account_balance_wallet_outlined, IconTone.amber,
        pending ? 'Debe ${money(number(v['balance']))}' : 'Pagado',
        pending ? StatusTone.warning : StatusTone.success),
      'Anuladas' => (Icons.block, IconTone.danger, 'Anulada', StatusTone.danger),
      _ when v['paymentPending'] == true => (Icons.receipt_long_outlined, IconTone.amber,
        'Por confirmar', StatusTone.warning),
      _ => (Icons.receipt_long_outlined, IconTone.primary,
        (v['payments'] as Map? ?? const {}).keys.join(' + '), StatusTone.info),
    };
  }

  Widget _historyTile(Data v) {
    final kind = _kind(v);
    final (icon, tone, label, status) = _historyLook(v);
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: ToneIcon(icon, tone: tone),
      title: Text('${v['customer'] ?? 'Público general'}',
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall),
      subtitle: Text('${kind == 'Cotizaciones' ? 'Cotización' : 'Venta #${v['id']}'}'
          ' · ${displayStamp(v['at'])}', maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: FittedBox(fit: BoxFit.scaleDown, child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(money(number(v['total'])), style: theme.textTheme.titleSmall),
          if (label.isNotEmpty) ...[
            const SizedBox(height: 4),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 130),
              child: StatusPill(label, tone: status)),
          ],
        ],
      )),
      onTap: () => _openHistory(v),
    );
  }

  Data _currentSale(Data v) =>
      s.rows('sales').firstWhere((r) => r['id'] == v['id']);

  Future<void> _openHistorySale(Data v, String kind) => showSaleReceipt(
    context,
    sale: kind == 'Créditos' ? {...v, 'creditTemplate': s.data['creditTemplate']} : v,
    printer: Map<String, dynamic>.from(s.data['printer']),
    customers: s.names('customers'),
    phone: contactPhone(s, v['customer']),
    onVoid: kind != 'Ventas' ? null : (reason, restore) async {
      if (!await ownerAccess(context, detail: 'Para anular una venta')) return false;
      final ok = await save(() => s.voidSale(_currentSale(v), reason, restoreStock: restore));
      if (ok) toast('Se anuló la venta #${v['id']}');
      return ok;
    },
    onCorrect: kind != 'Ventas' ? null : () => _correctSale(v),
    // Ya comprobado, la foto no hace falta y deja de ocupar espacio.
    onPaid: kind != 'Ventas' || v['paymentPending'] != true ? null : () async {
      final ok = await save(() => _currentSale(v)..remove('paymentPending')..remove('paymentProof'));
      if (ok) toast('Pago de la venta #${v['id']} confirmado');
      return ok;
    },
  );

  /// Anula la venta original y devuelve sus productos al carrito.
  Future<bool> _correctSale(Data v) async {
    if (!await ownerAccess(context, detail: 'Para corregir una venta') || !mounted) return false;
    if (cart.isNotEmpty) {
      toast('Finaliza o vacía el carrito actual antes de corregir.');
      return false;
    }
    final lines = (v['lines'] as List).cast<Map>();
    if (lines.any((l) => l['variable'] == true || s.product('${l['sku']}') == null ||
        s.product('${l['sku']}')?['archived'] == true)) {
      toast('La venta contiene productos no disponibles para corregir.');
      return false;
    }
    final ok = await save(() =>
        s.voidSale(_currentSale(v), 'Error al cobrar · corrección'));
    if (!ok || !mounted) return false;
    for (final l in lines) {
      final code = '${l['sku']}';
      cart[code] = (cart[code] ?? 0) + number(l['qty']);
    }
    orderDiscount = number(v['discount']).round();
    orderNote = '${v['note'] ?? ''}';
    activeQuote = null;
    go(1);
    refresh();
    toast('Corrige los productos y revisa el cobro.');
    return true;
  }

  Future<void> _historyQuote(Data q) => showDialog<void>(
    context: context,
    builder: (ctx) => AppDialog(
      title: 'Cotización',
      message: '${q['customer']} · ${q['status']} · ${displayStamp(q['at'])}',
      icon: Icons.request_quote_outlined,
      buttonsWidth: 340,
      secondary: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
      primary: FilledButton(
        onPressed: () { Navigator.pop(ctx); go(15); },
        child: const Text('Ir a cotizaciones')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in q['lines'] as List? ?? const [])
          Padding(padding: const EdgeInsets.only(bottom: 4),
            child: Text('${qty(number(l['qty']))} × ${l['name']}')),
        const Divider(),
        Text('Total: ${money(number(q['total']))}',
          style: Theme.of(ctx).textTheme.titleMedium),
        if (AppFeatures.pdfAvailable) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Ver PDF'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Cotización')),
                body: DocumentPreview(filename: 'cotizacion-${q['id']}.pdf',
                  generate: () => quotePdfBytes(q)))));
            }),
        ],
      ]),
    ),
  );
}
