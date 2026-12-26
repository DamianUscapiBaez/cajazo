// El documento y las acciones de impresión no crean ni modifican turnos.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';

Future<void> printCashReport(Data data) => cashReport(data);

class CashReportScreen extends StatelessWidget {
  final Data data;
  const CashReportScreen({super.key, required this.data});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(data['end'] == null ? 'Reporte de turno' : 'Reporte de cierre')),
    body: SafeArea(child: !AppFeatures.pdfAvailable ? _CashReportDetails(data: data) : DocumentPreview(
      generate: () => cashReportPdf(data),
      filename: 'cuadre-caja.pdf',
    )),
  );
}

class _CashReportDetails extends StatelessWidget {
  final Data data;
  const _CashReportDetails({required this.data});
  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 760),
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('${data['box']} · ${data['start'] ?? ''} — ${data['end'] ?? 'Activo'}'),
      const SizedBox(height: 12),
      Card(child: Column(children: [
        for (final field in const {
          'opening':'Apertura','total':'Total vendido','cash':'Efectivo esperado',
          'count':'Efectivo contado','difference':'Diferencia','income':'Cobrado',
          'credit':'Crédito','expenses':'Gastos','withdrawals':'Retiros',
          'remainingCash':'Sencillo','netProfit':'Ganancia estimada',
        }.entries) ListTile(title: Text(field.value), trailing: Text(
          data[field.key] == null ? 'Sin registrar' : money(number(data[field.key])))),
        for (final e in (data['expectedMethods'] as Map? ?? {}).entries)
          ListTile(title: Text('${e.key} · saldo esperado'),
            trailing: Text(money(number(e.value)))),
      ])),
      const SizedBox(height: 12),
      const Text(AppFeatures.pdfUnavailable),
    ]),
  ));
}
