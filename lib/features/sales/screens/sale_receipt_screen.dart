import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

/// Presenta el resumen sin desmontar la navegación en pantallas amplias.
Future<void> showSaleReceipt(BuildContext context, {
  required Data sale, required Data printer, bool completed = false,
  Future<bool> Function(String,bool)? onVoid, Future<bool> Function()? onCorrect, Future<bool> Function()? onPaid, List<String> customers = const [], String? phone,
}) async {
  final screen = SaleReceiptScreen(sale: sale, printer: printer, completed: completed, onVoid:onVoid,onCorrect:onCorrect,onPaid:onPaid,customers:customers,phone:phone);
  if (AppLayout.desk(context)) {
    await showDialog<void>(context: context, builder: (ctx) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: 900, height: MediaQuery.sizeOf(ctx).height * .85, child: screen),
    ));
  } else {
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => screen));
  }
}

/// Reads the committed sale snapshot; document actions never register another sale.
class SaleReceiptScreen extends StatefulWidget {
  final Data sale, printer;
  final bool completed;
  final Future<bool> Function(String,bool)? onVoid;
  final Future<bool> Function()? onCorrect, onPaid;
  final List<String> customers;

  /// WhatsApp del cliente, si lo tiene guardado.
  final String? phone;
  const SaleReceiptScreen({super.key, required this.sale, required this.printer, this.completed = false,this.onVoid,this.onCorrect,this.onPaid,this.customers=const [],this.phone});
  @override
  State<SaleReceiptScreen> createState() => _SaleReceiptScreenState();
}
class _SaleReceiptScreenState extends State<SaleReceiptScreen> {
  bool busy = false;
  Data get sale => widget.sale;
  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try { await action(); } catch (_) {
      if (mounted) showNotice(context, 'No se pudo preparar el comprobante. La venta sigue guardada.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> preview() async {
    if (!AppFeatures.pdfAvailable) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => _ReceiptPreview(sale: sale, printer: widget.printer)));
  }
  Future<void> editSale(bool cancel) async {
    var reason = 'Error al cobrar';
    var restore = true;
    var note = '';
    final accepted = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AppDialog(
      title: cancel ? '¿Anular venta?' : '¿Corregir venta?',
      message: cancel
          ? 'Confirma que devolviste el pago e indica qué pasó con los productos.'
          : 'Se anula la venta original y sus productos vuelven al stock. Corrige el carrito y registra el cobro correcto; si ya recibiste el dinero, no lo cobres dos veces.',
      icon: cancel ? Icons.block : Icons.edit_outlined,
      danger: cancel,
      maxWidth: 460,
      secondary: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
      primary: FilledButton(
        style: cancel ? dangerButton(ctx) : null,
        onPressed: cancel && reason == 'Otro' && note.trim().isEmpty ? null : () => Navigator.pop(ctx, true),
        child: Text(cancel ? 'Anular' : 'Corregir')),
      child: !cancel ? null : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in ['Devolución del cliente', 'Error al cobrar', 'Cliente canceló', 'Producto dañado', 'Otro'])
            ChoiceChip(label: Text(r), selected: reason == r,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => update(() => reason = r)),
        ]),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: true, label: Text('Vuelven al stock')),
            ButtonSegment(value: false, label: Text('Son pérdida')),
          ],
          selected: {restore},
          onSelectionChanged: (v) => update(() => restore = v.first),
        ),
        const SizedBox(height: 16),
        TextField(onChanged: (v) => update(() => note = v), maxLines: 2, minLines: 1,
          decoration: InputDecoration(labelText: reason == 'Otro' ? 'Motivo obligatorio' : 'Nota opcional')),
      ]),
    )));
    if (accepted != true || !mounted) return;
    await perform(() async {
      final ok = cancel ? await widget.onVoid!('$reason${note.trim().isEmpty ? '' : ' · ${note.trim()}'}', restore) : await widget.onCorrect!();
      if (ok && mounted) Navigator.pop(context);
    });
  }
  /// Venta cobrada con una foto: falta ver que el dinero llegó.
  Widget _pendingPayment() {
    final theme = Theme.of(context);
    final raw = '${(sale['paymentProof'] as Map?)?['image'] ?? ''}';
    return Card(margin: const EdgeInsets.only(bottom: 16), child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Align(alignment: Alignment.centerLeft,
          child: StatusPill('Por confirmar', tone: StatusTone.warning)),
        const SizedBox(height: 8),
        Text('Revisa en tu Yape, Plin o banco que el dinero llegó.', style: theme.textTheme.bodyMedium),
        if (raw.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(height: 280, child: InteractiveViewer(child: StoredImage(raw, cacheWidth: 900))),
        ],
        if (widget.onPaid != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: busy ? null : () => perform(() async {
            if (await widget.onPaid!() && mounted) Navigator.pop(context);
          }), icon: const Icon(Icons.check), label: const Text('El pago sí llegó')),
          const SizedBox(height: 4),
          Text('Si no llegó, anula la venta más abajo.', textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall),
        ],
      ])));
  }

  /// Rótulo a la izquierda y valor pegado al borde derecho.
  Widget _line(String label, String value, {String? detail, bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: strong ? const TextStyle(fontWeight: FontWeight.w700) : null),
        if (detail != null) Text(detail, style: Theme.of(context).textTheme.bodySmall),
      ])),
      const SizedBox(width: 12),
      Expanded(child: Text(value, textAlign: TextAlign.end,
        style: const TextStyle(fontWeight: FontWeight.w700))),
    ]));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final credit = isCreditSale(sale);
    final voided = sale['voided'] == true;
    final payments = (sale['payments'] as Map?) ?? {};
    final lines = (sale['lines'] as List?) ?? [];
    return Scaffold(appBar: AppBar(title: Text(credit ? (widget.completed ? 'Crédito registrado' : 'Detalle de crédito') : (widget.completed ? 'Venta completada' : 'Detalle de venta'))),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: ListView(padding: const EdgeInsets.all(20), children: [
        if (widget.completed) Icon(Icons.check_circle_rounded, size: 64, color: theme.brightness == Brightness.dark ? statusSuccess.$2 : statusSuccess.$1),
        const SizedBox(height: 12),
        Text(money(sale['total']), textAlign: TextAlign.center, style: theme.textTheme.displaySmall),
        Text('${credit ? 'CR-' : 'Venta #'}${sale['id']} · ${displayStamp(sale['at'])}', textAlign: TextAlign.center),
        if (voided) Padding(padding: const EdgeInsets.only(top: 8), child: Center(
          child: StatusPill("Anulada · ${sale['voidReason'] ?? ''}", tone: StatusTone.danger))),
        const SizedBox(height: 12),
        if (!voided && sale['paymentPending'] == true) _pendingPayment(),
        TicketCard(child: Column(children: [
          for (final entry in {'Cliente':sale['customer'], 'Vendedor':sale['seller'], 'Caja':sale['box']}.entries) _line(entry.key, '${entry.value ?? "—"}'),
          const TicketDivider(),
          for (final l in lines) ListTile(contentPadding: EdgeInsets.zero, title: Text('${l['name']}'), subtitle: Text("${qty(l['qty'])} ${l['unit'] ?? ''} × ${money(l['unitPrice'])}${(l['lots'] as List? ?? []).map((v)=>'\nLote ${v['numeroLote']} · ${v['cantidad']}').join()}"), trailing: Text(money(l['amount']))),
          const TicketDivider(),
          if (sale['subtotal'] != null) _line('Subtotal', money(sale['subtotal'])),
          if (number(sale['discount']) > 0) _line('Descuento', money(sale['discount'])),
          for (final e in payments.entries) _line('${e.key}', money(e.value),
            detail: (sale['paymentRefs'] as Map?)?[e.key] == null ? null
                : 'Código ${(sale['paymentRefs'] as Map)[e.key]}'),
          if (sale['received'] != null) _line('Recibido', money(sale['received'])),
          if (sale['change'] != null) _line('Vuelto', money(sale['change']), strong: true),
          if (number(sale['balance']) > 0)
            _line('Saldo pendiente', money(sale['balance']), strong: true),
          if ('${sale['note'] ?? ""}'.isNotEmpty) Text('${sale['note']}'),
        ])),
        const SizedBox(height: 16),
        if (!voided && !AppFeatures.pdfAvailable) const Padding(padding: EdgeInsets.only(bottom: 12), child: InfoNote(AppFeatures.pdfUnavailable)),
        if (busy) const LinearProgressIndicator(),
        if (!voided && (credit || number(sale['balance']) <= 0)) OutlinedButton.icon(onPressed: busy || !AppFeatures.pdfAvailable ? null : preview, icon: const Icon(Icons.receipt_long_outlined), label: Text(credit ? 'Ver constancia PDF' : 'Previsualizar ticket')),
        const SizedBox(height: 8),
        if (!voided) ...[
        OutlinedButton.icon(onPressed: busy ? null : () => perform(() async {
          if (!await openWhatsapp(saleMessage(sale), widget.phone) && mounted) showNotice(context, 'No se pudo abrir WhatsApp');
        }), icon: const Icon(Icons.chat_outlined), label: const Text('Enviar por WhatsApp')),
        const SizedBox(height: 8),
        if (kIsWeb)
          OutlinedButton.icon(onPressed: busy || !AppFeatures.pdfAvailable ? null : () => perform(() async {
            await downloadPdf(await document(sale['company'], [], sale: sale, printer: widget.printer), '${credit ? 'Credito' : 'Venta'}-${sale['id']}.pdf');
          }), icon: const Icon(Icons.download_outlined), label: const Text('Descargar PDF'))
        else
          OutlinedButton.icon(onPressed: busy || !AppFeatures.pdfAvailable ? null : () => perform(() async { await Printing.sharePdf(bytes: await document(sale['company'], [], sale:sale, printer:widget.printer), filename:'${credit ? 'Credito' : 'Venta'}-${sale['id']}.pdf'); }), icon: const Icon(Icons.share_outlined), label: const Text('Compartir PDF')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: busy || !AppFeatures.pdfAvailable ? null : () => perform(() => ticket(sale, widget.printer)), icon: const Icon(Icons.print_outlined), label: Text(credit ? 'Imprimir constancia' : 'Imprimir ticket')),
        if(widget.onCorrect != null) OutlinedButton.icon(onPressed:busy?null:()=>editSale(false),icon:const Icon(Icons.edit_outlined),label:const Text('Corregir venta')),
        if(widget.onVoid != null) OutlinedButton.icon(onPressed:busy?null:()=>editSale(true),icon:const Icon(Icons.block),label:const Text('Anular venta'),style:OutlinedButton.styleFrom(foregroundColor:theme.colorScheme.error)),
        ],
        const SizedBox(height: 12),
        widget.completed
          ? ChargeButton(onPressed: busy ? null : () => Navigator.pop(context),
              icon: Icons.storefront, label: 'Seguir vendiendo')
          : FilledButton.icon(onPressed: busy ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back), label: const Text('Volver al historial')),
      ])))));
  }
}
class _ReceiptPreview extends StatefulWidget {
  final Data sale, printer;
  const _ReceiptPreview({required this.sale, required this.printer});
  @override State<_ReceiptPreview> createState() => _ReceiptPreviewState();
}
class _ReceiptPreviewState extends State<_ReceiptPreview> {
  late String paper = '${widget.printer['paper'] ?? '80 mm'}';
  @override Widget build(BuildContext context) => Scaffold(appBar:AppBar(title:const Text('Previsualización')),body:SafeArea(child:Column(children:[
    if (!isCreditSale(widget.sale)) Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:8,children:[for(final p in ['58 mm','80 mm','A4']) ChoiceChip(label:Text(p),selected:paper==p,onSelected:(_)=>setState(()=>paper=p))])),
    Expanded(child: DocumentPreview(key: ValueKey(paper), generate: () => document(widget.sale['company'], [], sale: widget.sale, printer: {...widget.printer, 'paper': paper}), filename: '${isCreditSale(widget.sale) ? 'Credito' : 'Venta'}-${widget.sale['id']}.pdf')),
  ])));
}
