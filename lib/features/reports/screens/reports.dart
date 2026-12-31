// GUÍA DE MANTENIMIENTO: Interfaz del módulo reports. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Reportes e indicadores.
import 'package:flutter/material.dart';

import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/range_picker.dart';

import '../models/sales_summary.dart';

mixin ReportsModule on WorkspaceState {
  @override
  Widget reports() {
    final since = period == 'Hoy'
        ? date()
        : period == '7 días'
        ? DateTime.now()
              .subtract(const Duration(days: 6))
              .toIso8601String()
              .substring(0, 10)
        : period == 'Mes'
        ? DateTime(DateTime.now().year, DateTime.now().month).toIso8601String().substring(0, 10)
        : period == '30 días'
        ? DateTime.now()
              .subtract(const Duration(days: 29))
              .toIso8601String()
              .substring(0, 10)
        : '';
    final sales = s
        .rows('sales')
        .where(
          (v) =>
              v['voided'] != true && v['at'].toString().compareTo(
                    reportFrom.isEmpty ? since : reportFrom,
                  ) >=
                  0 &&
              (reportTo.isEmpty ||
                  v['at'].toString().substring(0, 10).compareTo(reportTo) <= 0),
        )
        .toList();
    final summary = SalesSummary.from(sales);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    final ranking = summary.ranking.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final custom = reportFrom.isNotEmpty;

    Widget block(String title, String empty, List<Widget> rows, {String? detail}) => Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(title, style: theme.textTheme.titleMedium)),
          if (detail != null) Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
            child: Text(detail, style: muted)),
          const SizedBox(height: 8),
          if (rows.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(empty, style: muted)),
          ...rows,
        ]),
      ),
    );

    return sheet('Reportes', [
      FilterBar(
        options: const ['Hoy', '7 días', 'Mes', '30 días', 'Todo', 'Rango'],
        selected: custom ? 'Rango' : period,
        icons: const {'Rango': Icons.calendar_month_outlined},
        labelOf: (v) => v == 'Rango' && custom
            ? '${displayStamp(reportFrom)} – ${displayStamp(reportTo)}' : v,
        onSelected: (value) async {
          if (value == 'Rango') {
            final range = await pickRange(context, initial: custom ? DateTimeRange(
              start: DateTime.parse(reportFrom), end: DateTime.parse(reportTo)) : null);
            if (range == null || !mounted) return;
            reportFrom = range.start.toIso8601String().substring(0, 10);
            reportTo = range.end.toIso8601String().substring(0, 10);
          } else {
            period = value;
            reportFrom = '';
            reportTo = '';
          }
          productLimit = 12;
          refresh();
        },
      ),
      tiles([
        StatCard(label: 'Ventas', value: money(summary.total),
          detail: plural(summary.count, 'operación', 'operaciones'),
          icon: Icons.receipt_long_outlined),
        StatCard(label: 'Ganancia bruta', value: money(summary.profit),
          detail: 'Margen ${summary.margin.toStringAsFixed(1)} %',
          icon: Icons.trending_up_rounded, tone: IconTone.aqua),
        StatCard(label: 'Ticket promedio', value: money(summary.average),
          detail: 'Por operación', icon: Icons.receipt_outlined, tone: IconTone.violet),
        StatCard(label: 'Descuentos', value: money(summary.discounts),
          detail: summary.peakHour == null ? 'Sin hora pico aún'
              : 'Hora pico: ${summary.peakHour}:00',
          icon: Icons.sell_outlined, tone: IconTone.amber),
      ]),
      tiles([
        block('Cobros por método', 'Sin cobros en este período', [
          for (final e in summary.payments.entries) Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(e.key)),
                Text(money(e.value), style: theme.textTheme.titleSmall),
              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: summary.collected > 0
                    ? (e.value / summary.collected).clamp(0.0, 1.0).toDouble() : 0.0,
                minHeight: 6,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ]),
          ),
        ], detail: 'Pagos al vender; no incluye abonos posteriores.'),
        block('Productos más vendidos', 'Sin ventas en este período', [
          for (final (i, e) in ranking.take(10).indexed) ListTile(
            dense: true,
            leading: CircleAvatar(radius: 13,
              backgroundColor: colors.surfaceContainer,
              foregroundColor: colors.onSurface,
              child: Text('${i + 1}', style: theme.textTheme.labelSmall)),
            title: Text(e.key, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium),
            trailing: Text(qty(e.value), style: theme.textTheme.titleSmall),
          ),
        ], detail: 'Cantidades por presentación y unidad'),
        block('Cantidades vendidas', 'Sin ventas en este período', [
          for (final e in summary.quantities.entries) ListTile(
            dense: true,
            title: Text(e.key, style: theme.textTheme.bodyMedium),
            trailing: Text(qty(e.value), style: theme.textTheme.titleSmall)),
        ], detail: 'Totales por unidad de medida'),
      ], max: 3, min: 320),
      section('Tickets del período'),
      if (sales.isEmpty)
        Card(child: CajitaEmpty(icon: Icons.insights_outlined,
          title: 'Sin ventas en este período',
          detail: 'Elige otro rango de fechas o registra una venta.'))
      else
        RecordTable(
          columns: [
            const RecordColumn('N.º', width: 72), const RecordColumn('Fecha', flex: 3),
            const RecordColumn('Cliente', flex: 4), const RecordColumn('Vendedor', flex: 3),
            const RecordColumn('Caja', flex: 3), const RecordColumn('Pago', flex: 3),
            const RecordColumn('Total', flex: 2, end: true),
            if (AppFeatures.pdfAvailable) const RecordColumn('', width: 48, end: true),
          ],
          count: sales.length,
          resetKey: '$period|$reportFrom|$reportTo',
          row: (i) {
            final v = sales[i];
            return RecordRow(
            cells: () => [
              CellText('#${v['id']}', strong: true), CellText(displayStamp(v['at']), muted: true),
              CellText('${v['customer']}'), CellText('${v['seller']}', muted: true),
              CellText('${v['box']}', muted: true),
              CellText((v['payments'] as Map? ?? const {}).keys.join(' + '), muted: true),
              CellText(money(number(v['total'])), strong: true),
              if (AppFeatures.pdfAvailable) IconButton(tooltip: 'Imprimir',
                onPressed: () => run(() => ticket(v, s.data['printer'])),
                icon: const Icon(Icons.print_outlined, size: 20)),
            ],
            compact: () => ListTile(
            title: Text('#${v['id']} · ${v['customer']}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${displayStamp(v['at'])} · ${v['seller']} · ${v['box']}\n'
                '${(v['payments'] as Map? ?? const {}).keys.join(' + ')}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(money(number(v['total'])), style: theme.textTheme.titleSmall),
              if (AppFeatures.pdfAvailable) IconButton(
                tooltip: 'Imprimir',
                onPressed: () => run(() => ticket(v, s.data['printer'])),
                icon: const Icon(Icons.print_outlined, size: 20),
              ),
            ]),
          ),
          );
          },
        ),
    ], detail: 'Análisis de ventas de tu negocio',
      button: Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: sales.isEmpty ? null : () => run(() => oncePerDay(context, s, 'ventas', 'Ya exportaste este archivo hoy. Mañana puedes hacerlo otra vez.', () async {
            final result = await exportFile('ventas-${date()}', 'csv', csvEncode([
              ['id', 'fecha', 'cliente', 'vendedor', 'total', 'saldo'],
              for (final v in sales) [
                v['id'], v['at'], v['customer'], v['seller'],
                number(v['total']) / 100, number(v['balance']) / 100,
              ],
            ]));
            toast(result);
            return result != exportCancelled;
          })),
          icon: const Icon(Icons.download, size: 19),
          label: const Text('CSV'),
        ),
        if (AppFeatures.pdfAvailable) OutlinedButton.icon(
          onPressed: sales.isEmpty ? null : () => run(() => oncePerDay(context, s, 'reporte', 'Ya exportaste este archivo hoy. Mañana puedes hacerlo otra vez.', () async {
            await shareSalesReport(s.data['company'] as Data, sales,
              custom ? '$reportFrom — $reportTo' : period);
            return true;
          })),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
          label: const Text('PDF'),
        ),
      ]));
  }
}
