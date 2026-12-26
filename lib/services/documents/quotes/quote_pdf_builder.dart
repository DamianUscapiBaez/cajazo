import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:pos_pro/data/store.dart';

import 'quote_template.dart';

/// Adaptador de documentos históricos: nunca recalcula un total registrado.
class QuotePdfData {
  final Data source;
  final Data company;
  final List<Data> lines;
  final QuoteTemplate template;
  final PdfColor accent;
  QuotePdfData(this.source)
    : company = Map<String, dynamic>.from(source['company'] as Map? ?? {}),
      lines = (source['lines'] as List? ?? const []).whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row)).toList(),
      template = QuoteTemplate.parse(source['template']),
      accent = PdfColor.fromInt(0xff000000 | (number(source['accent'] ?? 0xff52619a).toInt() & 0xffffff));

  String text(Object? value) => (value ?? '').toString().trim();
  String get business => text(company['name']).isEmpty ? 'Mi negocio' : text(company['name']);
  String get client => text(source['customer']).isEmpty ? 'Público general' : text(source['customer']);
  String get id => text(source['id']);
  String get date => text(source['at']);
  String get valid => text(source['valid']).isEmpty ? 'A consultar' : text(source['valid']);
  String get note => text(source['note']);
  String get footer => text(company['ticketFooter'] ?? company['footer']);
  int get total => number(source['total']).round();
  int get discount => number(source['discount']).round();
  int get subtotal => source['subtotal'] == null ? total + discount : number(source['subtotal']).round();
  List<String> get contact => [
    if (text(company['ruc']).isNotEmpty) 'RUC: ${company['ruc']}',
    if (text(company['address']).isNotEmpty) text(company['address']),
    if (text(company['phone']).isNotEmpty) 'Tel: ${company['phone']}',
  ];
  String quantity(Data line) => '${qty(number(line['qty']))} ${text(line['unit'])}'.trim();
  String price(Data line) {
    if (line['unitPrice'] != null) return money(number(line['unitPrice']));
    // Precio unitario no estaba registrado en documentos antiguos.
    return '—';
  }
}

/// Tres composiciones reales; comparten datos, no alteran importes ni stock.
/// Las tablas/columnas superiores son paginables para cotizaciones largas.
class QuotePdfBuilder {
  final QuotePdfData data;
  final pw.MemoryImage? logo;
  QuotePdfBuilder(this.data, this.logo);
  PdfColor get accent => data.accent;
  static const ink = PdfColors.grey900;
  static const muted = PdfColors.grey700;
  pw.Text text(String value, {double size = 10, bool bold = false, PdfColor color = ink}) =>
    pw.Text(value, style: pw.TextStyle(fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color));
  pw.Widget companyInfo({PdfColor color = ink, double size = 19}) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      text(data.business, size: size, bold: true, color: color),
      for (final line in data.contact) text(line, size: 9, color: color),
    ]);
  pw.Widget logoBox({double size = 44}) => logo == null
    ? pw.SizedBox()
    : pw.Padding(padding: const pw.EdgeInsets.only(right: 12),
        child: pw.Image(logo!, width: size, height: size, fit: pw.BoxFit.contain));
  pw.Widget meta() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    text('Cliente: ${data.client}', bold: true),
    pw.SizedBox(height: 4),
    text('Fecha: ${data.date}    |    Válida hasta: ${data.valid}', color: muted),
  ]);
  pw.Widget amountRow(String label, int amount, {bool strong = false, PdfColor color = ink}) =>
    pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [text(label, bold: strong, color: color), text(money(amount), size: strong ? 19 : 10, bold: strong, color: color)]));
  pw.Widget table({required bool dense}) => pw.TableHelper.fromTextArray(
    headers: const ['Descripción', 'Cantidad', 'P. unit.', 'Importe'],
    data: [for (final row in data.lines) [data.text(row['name']), data.quantity(row), data.price(row), money(number(row['amount']))]],
    headerDecoration: pw.BoxDecoration(color: dense ? PdfColors.grey200 : accent),
    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9,
        color: dense ? ink : PdfColors.white),
    cellStyle: const pw.TextStyle(fontSize: 9),
    cellPadding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: dense ? 5 : 9),
    border: pw.TableBorder(horizontalInside: const pw.BorderSide(color: PdfColors.grey300, width: .45),
      bottom: const pw.BorderSide(color: PdfColors.grey300, width: .6)),
    columnWidths: const {0: pw.FlexColumnWidth(3.3), 1: pw.FlexColumnWidth(1.4), 2: pw.FlexColumnWidth(1.2), 3: pw.FlexColumnWidth(1.4)},
    cellAlignments: const {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
  );
  pw.Widget summary({bool tinted = false}) => pw.Align(alignment: pw.Alignment.centerRight,
    child: pw.Container(width: 220, padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(color: tinted ? PdfColors.grey100 : PdfColors.white,
        border: pw.Border.all(color: PdfColors.grey300, width: .6)),
      child: pw.Column(children: [
        amountRow('Subtotal', data.subtotal),
        if (data.discount > 0) amountRow('Descuento', data.discount),
        pw.Divider(color: PdfColors.grey300),
        amountRow('Total', data.total, strong: true, color: accent),
      ])));
  pw.Widget endNote() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    if (data.note.isNotEmpty) ...[text('Observaciones', bold: true), pw.SizedBox(height: 5), text(data.note), pw.SizedBox(height: 12)],
    if (data.footer.isNotEmpty) text(data.footer, color: muted),
  ]);

  List<pw.Widget> executive() => [
    pw.Container(padding: const pw.EdgeInsets.all(16), color: PdfColors.grey100,
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        logoBox(), pw.Expanded(child: companyInfo()),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          text('COTIZACIÓN', color: accent, bold: true, size: 15), text('#${data.id}', size: 9, color: muted),
        ]),
      ])),
    pw.Container(height: 3, color: accent), pw.SizedBox(height: 18), meta(),
    pw.SizedBox(height: 18), table(dense: false), pw.SizedBox(height: 18),
    summary(tinted: true), pw.SizedBox(height: 20), endNote(),
  ];

  List<pw.Widget> compact() => [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      logoBox(size: 30), pw.Expanded(child: companyInfo(size: 15)),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        text('COTIZACIÓN #${data.id}', color: accent, size: 11, bold: true),
        text('Fecha: ${data.date}', size: 9),
      ]),
    ]),
    pw.Divider(color: accent, thickness: 1),
    pw.Row(children: [
      pw.Expanded(child: text('Cliente: ${data.client}', bold: true)),
      text('Vigencia: ${data.valid}', size: 9),
    ]),
    pw.SizedBox(height: 9), table(dense: true), pw.SizedBox(height: 10),
    summary(), pw.SizedBox(height: 10), endNote(),
  ];

  List<pw.Widget> editorial() => [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Container(width: 5, height: 54, color: accent), pw.SizedBox(width: 12),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        text('Propuesta comercial', size: 12, color: muted),
        text('Cotización', size: 30, color: accent, bold: true),
        text('Referencia #${data.id}', size: 9),
      ])),
      logoBox(size: 54),
    ]),
    pw.SizedBox(height: 20),
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: companyInfo(size: 15)), pw.SizedBox(width: 18),
      pw.Expanded(child: meta()),
    ]),
    pw.SizedBox(height: 24), text('Productos y servicios', size: 13, color: accent, bold: true),
    pw.SizedBox(height: 8), table(dense: true), pw.SizedBox(height: 18),
    pw.Container(padding: const pw.EdgeInsets.all(16), color: PdfColors.grey100,
      child: pw.Column(children: [
        amountRow('Subtotal', data.subtotal),
        if (data.discount > 0) amountRow('Descuento', data.discount),
        pw.Divider(color: PdfColors.grey300),
        amountRow('Inversión total', data.total, strong: true, color: accent),
      ])),
    pw.SizedBox(height: 24), endNote(),
  ];

  void addTo(pw.Document document) {
    document.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, maxPages: 500,
      margin: pw.EdgeInsets.all(data.template == QuoteTemplate.compact ? 30 : 42),
      footer: (context) => pw.Column(children: [
        pw.Divider(color: PdfColors.grey300, thickness: .5),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          text('Cotización sin valor fiscal', size: 8, color: muted),
          text('${context.pageNumber} / ${context.pagesCount}', size: 8, color: muted),
        ]),
      ]),
      build: (_) => switch (data.template) {
        QuoteTemplate.executive => executive(),
        QuoteTemplate.compact => compact(),
        QuoteTemplate.editorial => editorial(),
      }));
  }
}
