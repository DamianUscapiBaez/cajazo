// Consulta de cierres: filtros de periodo y acceso al documento de cada turno.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/range_picker.dart';

import '../repositories/cash_repository.dart';
import '../widgets/cash_widgets.dart';
import 'cash_report_screen.dart';

class CashHistoryScreen extends StatefulWidget {
  final CashRepository repo;
  const CashHistoryScreen({super.key, required this.repo});
  @override
  State<CashHistoryScreen> createState() => _CashHistoryScreenState();
}

class _CashHistoryScreenState extends State<CashHistoryScreen> {
  String filter = 'Todo';
  String? boxFilter;
  DateTimeRange? range;
  bool includes(Data row) {
    if (filter == 'Todo') return true;
    final date = DateTime.tryParse(row['end'].toString());
    if (date == null) return false;
    final today = DateUtils.dateOnly(DateTime.now());
    final day = DateUtils.dateOnly(date);
    return switch(filter) {
      'Hoy' => day == today,
      'Semana' => !day.isBefore(today.subtract(Duration(days: today.weekday - 1))) && !day.isAfter(today),
      'Mes' => day.year == today.year && day.month == today.month,
      _ => range != null && !day.isBefore(range!.start) && !day.isAfter(range!.end),
    };
  }

  Future<void> choose(String value) async {
    if (value == 'Fechas') {
      final selected = await pickRange(context, initial: range);
      if (!mounted || selected == null) return;
      range = selected;
    }
    setState(() => filter = value);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final all = widget.repo.history();
    final names = {...widget.repo.boxes, ...all.map((r) => r['box'].toString())}.toList();
    final rows = all.where((r) => (boxFilter == null || r['box'] == boxFilter) && includes(r)).toList();
    return Scaffold(appBar: AppBar(title: const Text('Historial de cajas')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Consulta el cuadre y el reporte de cada cierre.', style: TextStyle(color: c.onSurfaceVariant)),
          const SizedBox(height: 16),
          FilterBar(
            options: const ['Todo', 'Hoy', 'Semana', 'Mes', 'Fechas'],
            selected: filter,
            icons: const {'Fechas': Icons.calendar_month_outlined},
            onSelected: choose,
          ),
          if(filter == 'Fechas' && range != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text('${MaterialLocalizations.of(context).formatShortDate(range!.start)} – ${MaterialLocalizations.of(context).formatShortDate(range!.end)}')),
          if (names.length > 1) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: boxFilter ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Filtrar por caja'),
              items: [const DropdownMenuItem(value: '', child: Text('Todas las cajas')),
                for (final name in names) DropdownMenuItem(value: name, child: Text(name))],
              onChanged: (v) => setState(() => boxFilter = v == null || v.isEmpty ? null : v),
            ),
          ],
          const SizedBox(height: 20),
          if (rows.isEmpty) const Card(child: CajitaEmpty(icon: Icons.history,
            title: 'No hay cierres en este periodo',
            detail: 'Cada turno que cierres quedará guardado aquí.')),
          for(final row in rows) Padding(padding: const EdgeInsets.only(bottom: 14),
            child: CashCard(title: row['box'].toString(), subtitle: 'Cierre: ${displayStamp(row['end'])}',
              icon: Icons.lock_outline, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Apertura: ${displayStamp(row['start'])}', style: t.textTheme.bodySmall),
                const SizedBox(height: 8),
                CashGrid(children: [
                  CashMetric(label: 'Vendido', value: cashValue(row,'total'), icon: Icons.receipt_long_outlined),
                  CashMetric(label: 'Contado', value: cashValue(row,'count'), icon: Icons.payments_outlined),
                  CashMetric(label: 'Diferencia', value: cashValue(row,'difference'), icon: Icons.calculate_outlined,
                    accent: number(row['difference']) < 0 ? c.error : c.primary),
                ]),
                const SizedBox(height: 8),
                if (row.containsKey('remainingCash')) CashLine('Dinero para el próximo turno', cashValue(row, 'remainingCash')),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(
                    builder: (_) => CashReportScreen(data: widget.repo.summary(row)))),
                  icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(AppFeatures.pdfAvailable ? 'Ver detalle y PDF' : 'Ver detalle')),
              ]))),
        ]),
      ))),
    );
  }
}
