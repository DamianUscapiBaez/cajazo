// GUÍA DE MANTENIMIENTO: Interfaz del módulo credit. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Cotizaciones, créditos, importación de productos y movimientos de efectivo.
import 'package:flutter/material.dart';

import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/directories/repositories/contact_repository.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_card.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';

import '../widgets/document_color_picker.dart';
import '../widgets/quote_editor.dart';
import '../widgets/quote_template_picker.dart';

/// Cotizaciones, créditos, importación de productos y movimientos de efectivo.
mixin ProToolsModule on WorkspaceState {
  /// Guarda una cotización a partir de los productos seleccionados.
  @override
  Future<void> saveQuote({String? customer}) async {
    if (cart.isEmpty || busy) return;
    final subtotal = total;
    final discount = orderDiscount.clamp(0, subtotal > 0 ? subtotal - 1 : 0).toInt();
    final result = await showQuoteEditor(context,
      contacts: ContactRepository(s, save),
      customer: customer ?? 'Público general', note: orderNote,
      total: subtotal - discount,
      template: QuoteTemplate.parse(s.data['quoteTemplate']),
      accent: number(s.data['quoteAccent'] ?? 0xff52619a).toInt(),
      onSave: (d) => save(() {
        if (cart.isEmpty || cart.keys.any((code) => cartProduct(code) == null)) {
          throw StateError('Revisa los productos de la cotización.');
        }
        if (d['customer'] != 'Público general' && !s.names('customers').contains(d['customer'])) {
          throw StateError('Cliente no disponible.');
        }
        final lines = <Data>[
          for (final e in cart.entries) {
            'name': productDisplayName(cartProduct(e.key)!),
            'sku': e.key, 'qty': e.value, 'unit': cartProduct(e.key)!['unit'],
            'unitPrice': s.unitPrice(cartProduct(e.key)!, e.value),
            'amount': s.lineTotal(cartProduct(e.key)!, e.value),
          },
        ];
        final currentTotal = lines.fold<int>(0, (a,l) => a + number(l['amount']).round());
        if (currentTotal != subtotal) throw StateError('Los precios cambiaron. Revisa el carrito.');
        s.rows('quotes').insert(0, {
          ...d, 'id': uid(), 'at': stamp(), 'status': 'Pendiente',
          'cart': Map.of(cart), 'lines': lines, 'subtotal': subtotal,
          'discount': discount, 'total': subtotal - discount,
          'variableProducts': Map.of(variableProducts)..removeWhere((k,v) => !cart.containsKey(k)),
          'company': Map.of(s.data['company'] as Data),
        });
      }),
    );
    if (result != true || !mounted) return;
    cart.clear();
    variableProducts.clear();
    orderDiscount = 0;
    orderNote = '';
    activeQuote = null;
    go(1);
    refresh();
    toast('Se guardó la cotización');
  }

  @override
  Widget quotesPage() {
    final quotes = s.rows('quotes');
    final pending = quotes.where((q) => q['status'] == 'Pendiente').length;
    return sheet('Cotizaciones', [
      if (quotes.isEmpty)
        Card(child: CajitaEmpty(icon: Icons.request_quote_outlined,
          title: 'Aún no hay cotizaciones',
          detail: 'Agrega productos al carrito y pulsa «Cotizar». No descuenta existencias.',
          action: FilledButton.icon(onPressed: () => go(1),
            icon: const Icon(Icons.add), label: const Text('Nueva cotización'))))
      else
        RecordTable(
          columns: const [
            RecordColumn('Cliente', flex: 4), RecordColumn('Fecha', flex: 3),
            RecordColumn('Vence', flex: 3), RecordColumn('Productos', flex: 5),
            RecordColumn('Estado', width: 116), RecordColumn('Total', flex: 2, end: true),
            RecordColumn('', width: 156, end: true),
          ],
          compactLayout: (items) => tiles(items, max: 2, min: 340),
          count: quotes.length,
          row: (i) {
            final q = quotes[i];
            return _quoteRow(q);
          },
        ),
      section('Diseño del PDF'),
      panel([
        Text('Se aplica a las próximas cotizaciones.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        QuoteTemplatePicker(
          selected: QuoteTemplate.parse(s.data['quoteTemplate']),
          accent: Color(number(s.data['quoteAccent'] ?? 0xff52619a).toInt()),
          onChanged: busy ? null : (style) async {
            await save(() => s.data['quoteTemplate'] = style.key);
          },
        ),
        const Text('Color del documento'),
        DocumentColorPicker(
          selected: number(s.data['quoteAccent'] ?? 0xff52619a).toInt(),
          onChanged: busy ? null : (color) async {
            await save(() => s.data['quoteAccent'] = color);
          },
        ),
        if (AppFeatures.pdfAvailable)
          OutlinedButton.icon(
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Ver ejemplo'),
            onPressed: () => _openQuotePdf(
              QuoteTemplate.parse(s.data['quoteTemplate']).title, 'ejemplo.pdf', {
                'company': s.data['company'], 'template': s.data['quoteTemplate'],
                'accent': s.data['quoteAccent'] ?? 0xff52619a,
                'customer': 'Cliente de ejemplo', 'at': stamp(), 'id': 'MUESTRA',
                'lines': [{'name': 'Producto de ejemplo', 'qty': 1, 'amount': 4500}],
                'total': 4500,
              }),
          )
        else
          const InfoNote(AppFeatures.pdfUnavailable),
      ]),
    ], detail: pending == 0 ? 'Presupuestos para tus clientes'
        : plural(pending, 'pendiente de respuesta', 'pendientes de respuesta'),
      button: quotes.isEmpty ? null : action('Nueva cotización', Icons.add, () => go(1)));
  }

  Future<void> _sendQuote(Data q) => run(() async {
    if (!await openWhatsapp(quoteMessage(q), contactPhone(s, q['customer']))) toast('No se pudo abrir WhatsApp');
  });

  void _openQuotePdf(String title, String filename, Data quote) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: DocumentPreview(filename: filename, generate: () => quotePdfBytes(quote)),
      )));

  Future<void> _cancelQuote(Data q) async {
    if (!await confirm('¿Cancelar cotización?', detail: 'Seguirá en el historial como cancelada.',
        action: 'Sí, cancelar', cancel: 'Volver', danger: true, icon: Icons.block)) return;
    if (await save(() => q['status'] = 'Cancelada')) {
      toast('Se canceló la cotización de ${q['customer']}');
    }
  }

  Widget _quoteState(Data q) => StatusPill('${q['status']}',
    tone: q['status'] == 'Pendiente' ? StatusTone.warning
        : q['status'] == 'Convertida' ? StatusTone.success : StatusTone.neutral);

  RecordRow _quoteRow(Data q) {
    final pending = q['status'] == 'Pendiente';
    final valid = '${q['valid'] ?? ''}';
    return RecordRow(
      compact: () => _quoteCard(q),
      onTap: AppFeatures.pdfAvailable
          ? () => _openQuotePdf('Cotización', 'cotizacion-${q['id']}.pdf', q) : null,
      cells: () => [
        CellText('${q['customer']}', strong: true),
        CellText(displayStamp(q['at']), muted: true),
        CellText(valid.isEmpty ? 'Sin vencimiento' : displayStamp(valid), muted: true),
        CellText((q['lines'] as List? ?? const [])
          .map((l) => '${qty(number(l['qty']))} × ${l['name']}').join(', '), muted: true),
        _quoteState(q),
        CellText(money(number(q['total'])), strong: true),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (pending) Flexible(child: Tooltip(message: 'Convertir en venta',
            child: OutlinedButton(onPressed: busy ? null : () => _convertQuote(q),
              child: const Text('Vender', maxLines: 1)))),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            onSelected: (v) {
              if (v == 'pdf') _openQuotePdf('Cotización', 'cotizacion-${q['id']}.pdf', q);
              if (v == 'whatsapp') _sendQuote(q);
              if (v == 'share') run(() => quotePdf(q));
              if (v == 'cancel') _cancelQuote(q);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'whatsapp', child: Text('Enviar por WhatsApp')),
              if (AppFeatures.pdfAvailable) ...const [
                PopupMenuItem(value: 'pdf', child: Text('Ver PDF')),
                PopupMenuItem(value: 'share', child: Text('Compartir PDF')),
              ],
              if (pending) const PopupMenuItem(value: 'cancel', child: Text('Cancelar cotización')),
            ],
          ),
        ]),
      ],
    );
  }

  Widget _quoteCard(Data q) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    final lines = q['lines'] as List? ?? const [];
    final pending = q['status'] == 'Pendiente';
    final valid = '${q['valid'] ?? ''}';
    return AppCard(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Text('${q['customer']}', maxLines: 1,
            overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium)),
          const SizedBox(width: 8),
          _quoteState(q),
        ]),
        Text('${displayStamp(q['at'])} · '
            '${valid.isEmpty ? 'Sin vencimiento' : 'Vence ${displayStamp(valid)}'}', style: muted),
        const SizedBox(height: 12),
        Text(money(number(q['total'])), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        for (final l in lines.take(3))
          Text('${qty(number(l['qty']))} × ${l['name']}', maxLines: 1,
            overflow: TextOverflow.ellipsis, style: muted),
        if (lines.length > 3) Text('y ${lines.length - 3} más', style: muted),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (pending) FilledButton.icon(
            onPressed: busy ? null : () => _convertQuote(q),
            icon: const Icon(Icons.shopping_cart_outlined, size: 19),
            label: const Text('Convertir en venta')),
          OutlinedButton.icon(
            onPressed: () => _sendQuote(q),
            icon: const Icon(Icons.chat_outlined, size: 19),
            label: const Text('WhatsApp')),
          if (AppFeatures.pdfAvailable) ...[
            OutlinedButton(
              onPressed: () => _openQuotePdf('Cotización', 'cotizacion-${q['id']}.pdf', q),
              child: const Text('Ver PDF')),
            OutlinedButton(
              onPressed: () => run(() => quotePdf(q)),
              child: const Text('Compartir PDF')),
          ],
          if (pending) TextButton(
            onPressed: busy ? null : () => _cancelQuote(q),
            child: const Text('Cancelar')),
        ]),
      ],
    ));
  }

  /// Pasa la cotización al carrito con sus productos y descuento.
  Future<void> _convertQuote(Data q) async {
    if (cart.isNotEmpty &&
        !await confirm('¿Reemplazar el carrito?',
            detail: 'Los productos actuales se cambian por los de esta cotización.', action: 'Reemplazar')) {
      return;
    }
    final map = (q['cart'] as Map).cast<String, num>();
    final custom = Map<String, Data>.from((q['variableProducts'] as Map? ?? {})
        .map((k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map))));
    if (map.entries.where((e) => !custom.containsKey(e.key)).any((e) =>
        s.product(e.key) == null || !stockAvailable(s.product(e.key)!, e.value))) {
      toast('Revisa las existencias de la cotización');
      return;
    }
    cart
      ..clear()
      ..addAll(map);
    variableProducts
      ..clear()
      ..addAll(custom);
    orderDiscount = number(q['discount']).toInt();
    orderNote = '${q['note'] ?? ''}';
    activeQuote = q['id'];
    go(1);
    toast('Verifica precios actuales antes de cobrar');
  }
}
