// GUÍA DE MANTENIMIENTO: Implementación del servicio documents. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajita | Exportaciones, importaciones y generación de documentos PDF.
import 'dart:convert';

import 'package:barcode/barcode.dart';
import 'package:file_saver/file_saver.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel, rootBundle;
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/reports/models/sales_summary.dart';
import 'package:pos_pro/services/backup/backup_file.dart';
import 'package:pos_pro/services/printers/printer_service.dart';
import 'package:pos_pro/services/security/owner_pin.dart';

import 'quotes/quote_pdf_builder.dart';

/// Fuentes locales Unicode, disponibles sin conexión.
Future<pw.Document> _newPdf() async {
  AppFeatures.requirePdf();
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Inter-Bold.ttf'),
  );
  return pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
}

// Acepta imágenes antiguas Base64 y las nuevas data URI del editor.
// Una imagen inválida no debe impedir emitir un comprobante.
pw.MemoryImage? _pdfImage(dynamic value, {bool compress = false}) {
  if (value is! String || value.trim().isEmpty) return null;
  try {
    final raw = value.trim();
    final bytes = raw.startsWith('data:')
        ? UriData.parse(raw).contentAsBytes()
        : base64Decode(raw);
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final resized = decoded.width > 800 || decoded.height > 800
        ? img.copyResize(decoded,
            width: decoded.width >= decoded.height ? 800 : null,
            height: decoded.height > decoded.width ? 800 : null)
        : decoded;
    return pw.MemoryImage(Uint8List.fromList(compress ? img.encodeJpg(resized, quality: 78) : img.encodePng(resized)));
  } catch (_) {
    return null;
  }
}

/// Lo que responde [exportFile] si la persona cierra la ventana de guardar.
const exportCancelled = 'Exportación cancelada';

Future<String> exportFile(String name, String ext, String content) =>
    exportBytes(name, ext, Uint8List.fromList(utf8.encode(content)));

Future<String> exportBytes(String name, String ext, Uint8List bytes) =>
    OwnerPin.instance.picking(() => _saveFile(name, ext, bytes));

Future<String> _saveFile(String name, String ext, Uint8List bytes) async {
  final type = switch (ext) {
    'html' => 'text/html',
    'csv' => 'text/csv',
    _ => 'application/octet-stream',
  };
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final result = await FileSaver.instance.saveAs(
      name: name, fileExtension: ext, bytes: bytes,
      mimeType: MimeType.custom, customMimeType: type,
    );
    return result == null
        ? exportCancelled
        : 'Archivo guardado · $result';
  }
  final path = await FileSaver.instance.saveFile(
    name: name, fileExtension: ext, bytes: bytes,
    mimeType: MimeType.custom, customMimeType: type,
  );
  return 'Exportación · $path';
}

/// Abre la hoja de Android para enviar un archivo a Drive, WhatsApp u otra app.
Future<void> shareFile(String name, Uint8List bytes) =>
    const MethodChannel('cajita/share').invokeMethod<void>('file', {'name': name, 'bytes': bytes});

/// Lee una copia `.cajita`, o una JSON de versiones anteriores. [password] se
/// pide solo si hace falta; recibe si la anterior no era. Nulo: se canceló.
Future<Data?> readBackup(Future<String?> Function(bool wrong) password) async {
  final file = await OwnerPin.instance.picking(() => openFile());
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (!isSealedBackup(bytes)) return decodeBackup(utf8.decode(bytes));
  for (var wrong = false; ; wrong = true) {
    final typed = await password(wrong);
    if (typed == null) return null;
    try {
      return decodeBackup(await openBackup(bytes, typed));
    } on WrongBackupPassword { /* Se vuelve a preguntar. */ }
  }
}

/// Valida y normaliza el contenido de una copia antes de restaurarla.
Data decodeBackup(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Data) throw const FormatException('Copia inválida');
  final rawData = decoded;
  // Una copia completa antigua puede no conocer preferencias nuevas.
  // No aceptamos un documento parcial como copia: perdería ventas o stock.
  for (final key in ['products', 'sales', 'log', 'sessions', 'company', 'customers']) {
    if (!rawData.containsKey(key)) {
      throw FormatException('Copia incompleta: falta $key');
    }
  }
  final d = <String, dynamic>{
    ...initialData(),
    ...rawData,
    'photoMode': rawData['photoMode'] ?? 'light',
    'realtimeEnabled': false,
    'variantsEnabled': rawData['variantsEnabled'] ?? (rawData['sizesEnabled'] == true || rawData['colorsEnabled'] == true || rawData['variantTypesEnabled'] == true),
    'suppliersEnabled': rawData['suppliersEnabled'] ?? (rawData['suppliers'] is List && (rawData['suppliers'] as List).isNotEmpty),
    'variantValues': rawData['variantValues'] ?? initialData()['variantValues'],
    'subcategoriesEnabled':
        rawData['subcategoriesEnabled'] ??
        (rawData['subcategories'] is List &&
            (rawData['subcategories'] as List).isNotEmpty),
    for (final k in [
      'lotsEnabled',
      'quotes',
      'receipts',
      'registerMoves',
      'shippingLabels',
      'subcategories',
      'units',
      'variantTypes',
      'productColors',
      'productSizes',
      'variantTypesEnabled',
      'sizesEnabled',
      'colorsEnabled',
    ])
      if (!rawData.containsKey(k)) k: initialData()[k],
  };
  for (final e in initialData().entries) {
    final v = d[e.key];
    if (e.value is List) {
      if (v is! List || v.any((r) => r is! Data)) {
        throw const FormatException('Lista inválida');
      }
    } else if (e.value is Map
        ? v is! Data
        : v.runtimeType != e.value.runtimeType) {
      throw const FormatException('Copia incompatible');
    }
  }
  if (!['dark', 'light', 'system'].contains(d['theme']) ||
      !['light', 'balanced'].contains(d['photoMode']) ||
      d['company']['name'] is! String) {
    throw const FormatException();
  }
  final check = Shop()..data = d;
  for (final key in ['boxes', 'staff', 'payments', 'brands', 'units']) {
    if (check.names(key).isEmpty) throw const FormatException();
  }
  final codes = <String>{};
  for (final p in check.rows('products')) {
    if (productCodes(p).any((code) => !codes.add(code)))
      throw const FormatException('Códigos duplicados en la copia');
    if (p['name'] is! String || p['sku'] is! String) {
      throw const FormatException();
    }
    base64Decode(p['image'] ?? '');
    if (p['lots'] != null && p['lots'] is! List)
      throw const FormatException('Lotes inválidos');
    for (final l in productLots(p)) {
      if (number(l['cantidad']) < 0 ||
          ((stockMode(p) == 'expiry' ||
                  '${l['fechaVencimiento'] ?? ''}'.isNotEmpty) &&
              DateTime.tryParse('${l['fechaVencimiento']}') == null) ||
          '${l['numeroLote'] ?? ''}'.trim().isEmpty)
        throw const FormatException('Lote inválido');
    }
    if (trackedUnits(p) > (lotUnits(p['stock']) < 0 ? 0 : lotUnits(p['stock'])))
      throw const FormatException('Saldo de lotes inválido');
  }
  return normalizeVariants(d);
}

String esc(dynamic v) => const HtmlEscape().convert((v ?? '').toString());
String htmlShop(Data company, List<Data> list) {
  final contact = (company['whatsapp'] ?? company['phone'] ?? '')
      .toString()
      .replaceAll(RegExp(r'[^0-9]'), '');
  final phone = contact.length == 9 ? '51$contact' : contact;
  final info = jsonEncode([
    for (final p in list)
      {'name': p['name'], 'sku': p['sku'], 'price': cents(p['price'])},
  ]).replaceAll('<', r'\u003c');
  final cards = list.asMap().entries.map((e) {
    final p = e.value;
    return """<article data-category="${esc(p['category'])}">${(p['image'] ?? '') == '' ? '<div class="empty">Producto</div>' : '<img alt="" src="data:image/${p['image'].toString().startsWith('iVBOR') ? 'png' : 'jpeg'};base64,${esc(p['image'])}">'}<div class="details"><small>${esc(p['category'])}</small><h3>${esc(p['name'])}</h3><b>${money(cents(p['price']))}</b><span> / ${esc(p['unit'])}</span><button onclick="add(${e.key})">Añadir al pedido</button></div></article>""";
  }).join();
  return """<!doctype html><html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(company['name'])}</title>
 <style>[hidden]{display:none!important}*{box-sizing:border-box}body{background:#f4f6f8;color:#14264b;font:15px system-ui;margin:0}header{background:#14264b;color:white;padding:22px}header>div,main{max-width:1200px;margin:auto}header h1{margin:4px 0;font-size:clamp(22px,5vw,38px)}header p{color:#d5e5eb}main{padding:20px}input,select,button{font:inherit;border:1px solid #dde4e9;border-radius:12px;padding:12px}button{cursor:pointer;background:#1d4ed8;color:white;border:none;font-weight:700}.controls{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:18px}input{flex:1;min-width:180px}#grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(170px,100%),1fr));gap:14px}article{background:white;border:1px solid #dde4e9;border-radius:18px;overflow:hidden}img,.empty{width:100%;height:155px;object-fit:contain;background:#fff}.empty{display:grid;place-items:center;background:#e8eeef;color:#567}.details{padding:12px}.details small{color:#637987}.details h3{font-size:16px;margin:7px 0;overflow-wrap:anywhere}.details b{font-size:20px;color:#1d4ed8}.details button{display:block;width:100%;margin-top:12px}#basket{position:sticky;bottom:0;background:#14264b;color:white;padding:12px;display:flex;gap:10px;align-items:center;justify-content:space-between}dialog{border:0;border-radius:20px;width:min(92vw,480px);max-height:85vh;color:#14264b}dialog::backdrop{background:#14264b99}.row{display:flex;align-items:center;gap:10px;margin:12px 0}.row span{flex:1}.row button{padding:8px}footer{padding:20px;color:#64748b}</style>
 <header><div><small>CATÁLOGO ONLINE</small><h1>${esc(company['name'])}</h1><p>${esc(company['tagline'] ?? 'Haz tu pedido de forma sencilla')}</p></div></header>
 <main><div class="controls"><input id="search" placeholder="Buscar productos" oninput="filter()"><select id="category" onchange="filter()"><option value="">Todas las categorías</option>${list.map((p) => p['category']).toSet().map((c) => '<option>${esc(c)}</option>').join()}</select></div><div id="grid">$cards</div><footer>Precios y disponibilidad sujetos a confirmación del negocio.</footer></main>
 <div id="basket"><span id="summary">Pedido vacío</span><button onclick="document.querySelector('dialog').showModal();render()">Ver pedido</button></div>
 <dialog><h2>Tu pedido</h2><div id="items"></div><select id="delivery"><option>Recojo en tienda</option><option>Delivery a coordinar</option></select><p id="total"></p><button onclick="send()">Enviar por WhatsApp</button> <button onclick="document.querySelector('dialog').close()">Cerrar</button></dialog>
 <script type="application/json" id="data">$info</script>
 <script>const products=JSON.parse(document.getElementById('data').textContent),cart={};const sol=n=>'S/ '+(n/100).toFixed(2);function filter(){const q=document.getElementById('search').value.toLowerCase(),c=document.getElementById('category').value;for(const el of document.querySelectorAll('article'))el.hidden=!el.textContent.toLowerCase().includes(q)||(c&&el.dataset.category!==c)}function add(i){cart[i]=(cart[i]||0)+1;render()}function remove(i){if(--cart[i]<=0)delete cart[i];render()}function render(){const list=document.getElementById('items');list.replaceChildren();let sum=0,count=0;for(const [i,n] of Object.entries(cart)){const p=products[i];sum+=p.price*n;count+=n;const row=document.createElement('div');row.className='row';const label=document.createElement('span');label.textContent=p.name+' × '+n+' · '+sol(p.price*n);row.append(label);for(const [op,fn] of [['−',()=>remove(i)],['+',()=>add(i)]]){const b=document.createElement('button');b.textContent=op;b.onclick=fn;row.append(b)}list.append(row)}document.getElementById('summary').textContent=count+' productos · '+sol(sum);document.getElementById('total').textContent='Total estimado '+sol(sum)}function send(){if(!Object.keys(cart).length)return;if(!'$phone'){alert('El negocio aún no ha configurado WhatsApp');return}let text='Hola, quiero solicitar este pedido:\\n';let sum=0;for(const [i,n] of Object.entries(cart)){text+=products[i].name+' × '+n+' · '+sol(products[i].price*n)+'\\n';sum+=products[i].price*n}text+='Total estimado '+sol(sum)+'\\n'+document.getElementById('delivery').value;window.open('https://wa.me/$phone?text='+encodeURIComponent(text),'_blank','noopener,noreferrer')}</script></html>""";
}

// --- Tickets de venta ------------------------------------------------------
// La plantilla es de solo lectura: usa la venta guardada, nunca recalcula
// descuentos/pagos ni registra una venta adicional. El catálogo PDF es aparte.

String _ticketText(Object? value) => (value ?? '').toString().trim();

String _ticketDate(Object? value) {
  final raw = _ticketText(value);
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  String two(int n) => n.toString().padLeft(2, '0');
  final hour = two(parsed.hour);
  final minute = two(parsed.minute);
  return '${two(parsed.day)}/${two(parsed.month)}/${parsed.year}  ·  $hour:$minute';
}

Future<Uint8List> _saleTicketPdf(
  Data company,
  Data sale,
  Data? printer,
) async {
  final pdf = await _newPdf();
  final paper = _ticketText(printer?['paper']);
  final a4 = paper == 'A4';
  final narrow = paper == '58 mm';
  final rollWidth = (narrow ? 58.0 : 80.0) * PdfPageFormat.mm;
  // El área imprimible suele ser menor que el ancho físico del rollo.
  final margin = a4 ? 36.0 : (narrow ? 5.0 : 4.0) * PdfPageFormat.mm;
  final bodySize = a4 ? 11.0 : narrow ? 8.4 : 9.5;
  final smallSize = a4 ? 9.5 : narrow ? 7.5 : 8.3;
  final titleSize = a4 ? 23.0 : narrow ? 12.5 : 15.5;
  final totalSize = a4 ? 19.0 : narrow ? 12.5 : 15.0;
  final ink = a4 ? PdfColor.fromHex('#17243A') : PdfColors.black;
  final subtle = PdfColor.fromHex('#454545');
  final rule = PdfColor.fromHex('#A0A0A0');
  final logo = printer?['showLogo'] == false ? null : _pdfImage(company['image']);

  String amount(Object? value) => money(number(value));
  final name = _ticketText(company['name']).isEmpty
      ? 'Mi negocio' : _ticketText(company['name']);
  final legal = _ticketText(company['legal']);
  final ruc = _ticketText(company['ruc']);
  final address = _ticketText(company['address']);
  final region = _ticketText(company['region']);
  final phone = _ticketText(company['phone']);
  final phoneLabel = phone.isEmpty ? '' : 'Tel. $phone';
  final dateLabel = _ticketDate(sale['at']);
  final id = _ticketText(sale['id']);
  final customer = _ticketText(sale['customer']);
  final seller = _ticketText(sale['seller']);
  final box = _ticketText(sale['box']);
  final note = _ticketText(sale['note']);
  // Un pie explícitamente vacío se respeta: el negocio puede ocultarlo.
  final footer = printer?['showFooter'] == false ? '' : _ticketText(
    company['ticketFooter'] ?? company['footer'] ?? printer?['footer']
        ?? '¡Gracias por tu compra!',
  );
  final lines = (sale['lines'] as List? ?? const [])
      .whereType<Map>()
      .toList();
  final payments = (sale['payments'] as Map? ?? const {});

  pw.TextStyle textStyle({
    double? size,
    bool bold = false,
    bool secondary = false,
  }) => pw.TextStyle(
    fontSize: size ?? bodySize,
    color: secondary ? subtle : ink,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  );

  pw.Widget centerText(String text, {double? size, bool bold = false,
    bool secondary = false}) => pw.Text(
    text,
    textAlign: pw.TextAlign.center,
    style: textStyle(size: size, bold: bold, secondary: secondary),
  );

  pw.Widget line(String label, String value, {bool bold = false,
    double? size, int valueFlex = 5}) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(vertical: a4 ? 3 : 2),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 5,
          child: pw.Text(label, style: textStyle(size: size, bold: bold)),
        ),
        pw.SizedBox(width: 5),
        pw.Expanded(
          flex: valueFlex,
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: textStyle(size: size, bold: bold),
          ),
        ),
      ],
    ),
  );

  pw.Widget separator({bool strong = false}) => pw.Divider(
    height: a4 ? 14 : 10,
    thickness: strong ? 0.9 : 0.45,
    color: strong ? ink : rule,
  );

  pw.Widget cell(pw.Widget child, {bool header = false}) => pw.Padding(
    padding: pw.EdgeInsets.symmetric(
      vertical: header ? (a4 ? 6 : 4) : (a4 ? 7 : 4),
      horizontal: a4 ? 5 : 1.5,
    ),
    child: child,
  );

  // No consultamos el precio actual del inventario al reimprimir. Si el
  // precio unitario no se guardó, solo se muestra cuando es deducible
  // exactamente de unidades enteras y del importe histórico de la línea.
  String lineDetails(Map product) {
    final unit = _ticketText(product['unit']);
    final count = number(product['qty']);
    final stored = product['unitPriceCents'];
    num? unitPrice = stored is num && stored.isFinite && stored > 0
        ? stored : null;
    final centsValue = number(product['amount']);
    if (unitPrice == null && count > 0 && count == count.truncateToDouble()) {
      final calculated = centsValue / count;
      if (calculated.isFinite && calculated == calculated.roundToDouble()) {
        unitPrice = calculated;
      }
    }
    if (unitPrice == null) return unit;
    return '${amount(unitPrice)}${unit.isEmpty ? '' : ' / $unit'}';
  }

  pw.Widget header() => pw.Column(
    mainAxisSize: pw.MainAxisSize.min,
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      if (logo != null) ...[
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Image(logo, width: a4 ? 78 : narrow ? 36 : 46,
              height: a4 ? 58 : narrow ? 36 : 46, fit: pw.BoxFit.contain),
          ],
        ),
        pw.SizedBox(height: 5),
      ],
      centerText(name, size: titleSize, bold: true),
      if (legal.isNotEmpty && legal != name)
        centerText(legal, size: smallSize, secondary: true),
      if (ruc.isNotEmpty) centerText('RUC $ruc', size: smallSize),
      if (address.isNotEmpty)
        centerText(address, size: smallSize, secondary: true),
      if (region.isNotEmpty && region != address)
        centerText(region, size: smallSize, secondary: true),
      if (phoneLabel.isNotEmpty)
        centerText(phoneLabel, size: smallSize, secondary: true),
      pw.SizedBox(height: a4 ? 18 : 10),
      separator(strong: true),
      centerText('NOTA DE VENTA', size: a4 ? 14 : bodySize + 1.1, bold: true),
      if (id.isNotEmpty) ...[
        pw.SizedBox(height: 2),
        centerText('#$id', size: a4 ? 13 : bodySize, bold: true),
      ],
      if (dateLabel.isNotEmpty) ...[
        pw.SizedBox(height: 3),
        centerText(dateLabel, size: smallSize, secondary: true),
      ],
      pw.SizedBox(height: a4 ? 12 : 6),
      if (customer.isNotEmpty)
        line('Cliente', customer, size: smallSize, valueFlex: 8),
      if (seller.isNotEmpty)
        line('Atendido por', seller, size: smallSize, valueFlex: 8),
      if (box.isNotEmpty)
        line('Caja', box, size: smallSize, valueFlex: 8),
      pw.SizedBox(height: 3),
    ],
  );

  // Columnas abiertas, sin recuadro pesado ni relleno de tinta. Se repite el
  // encabezado automáticamente cuando una venta extensa ocupa varias páginas.
  pw.Widget productsTable() => pw.Table(
    border: pw.TableBorder(
      top: pw.BorderSide(width: 0.65, color: ink),
      bottom: pw.BorderSide(width: 0.65, color: ink),
      horizontalInside: pw.BorderSide(width: 0.35, color: rule),
    ),
    columnWidths: {
      0: pw.FixedColumnWidth(a4 ? 64 : narrow ? 23 : 29),
      1: const pw.FlexColumnWidth(),
      2: pw.FixedColumnWidth(a4 ? 112 : narrow ? 53 : 64),
    },
    children: [
      pw.TableRow(
        repeat: true,
        children: [
          cell(pw.Text('Cant.', style: textStyle(size: smallSize, bold: true)),
            header: true),
          cell(pw.Text('Producto', style: textStyle(size: smallSize, bold: true)),
            header: true),
          cell(pw.Text('Importe', textAlign: pw.TextAlign.right,
            style: textStyle(size: smallSize, bold: true)), header: true),
        ],
      ),
      for (final product in lines)
        pw.TableRow(children: [
          cell(pw.Text(qty(number(product['qty'])), style: textStyle())),
          cell(pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(_ticketText(product['name']), style: textStyle(bold: true)),
              if (lineDetails(product).isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(lineDetails(product),
                  style: textStyle(size: smallSize, secondary: true)),
              ],
            ],
          )),
          cell(pw.Text(amount(product['amount']),
            textAlign: pw.TextAlign.right, style: textStyle())),
        ]),
    ],
  );

  pw.Widget heading(String text) => pw.Padding(
    padding: pw.EdgeInsets.only(top: a4 ? 12 : 7, bottom: 3),
    child: pw.Text(text, style: textStyle(size: smallSize, bold: true)),
  );

  List<pw.Widget> content() => [
    header(),
    productsTable(),
    pw.SizedBox(height: a4 ? 10 : 6),
    if (number(sale['discount']) > 0) ...[
      // Ambos valores provienen de la operación guardada.
      if (sale['subtotal'] != null)
        line('Subtotal', amount(sale['subtotal'])),
      line('Descuento', '-${amount(sale['discount'])}'),
    ],
    pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(width: 0.9, color: ink),
          bottom: pw.BorderSide(width: 0.9, color: ink),
        ),
      ),
      padding: pw.EdgeInsets.symmetric(vertical: a4 ? 9 : 5),
      child: line('TOTAL', amount(sale['total']), size: totalSize,
        bold: true, valueFlex: 9),
    ),
    if (payments.isNotEmpty) ...[
      heading('FORMA DE PAGO'),
      for (final entry in payments.entries)
        line(_ticketText(entry.key), amount(entry.value)),
    ],
    if (sale['received'] != null)
      line('Recibido', amount(sale['received'])),
    if (sale['change'] != null)
      line('Vuelto', amount(sale['change'])),
    if (number(sale['balance']) > 0) ...[
      separator(),
      line('Saldo pendiente', amount(sale['balance']), bold: true),
    ],
    if (note.isNotEmpty) ...[
      heading('Observaciones'),
      pw.Text(note, style: textStyle(size: smallSize)),
    ],
    pw.SizedBox(height: a4 ? 10 : 5),
    separator(),
    pw.SizedBox(height: a4 ? 5 : 3),
    if (footer.isNotEmpty) ...[
      centerText(footer, size: bodySize, bold: true),
      pw.SizedBox(height: 5),
    ],
    centerText('Comprobante interno · Sin valor fiscal',
      size: smallSize, secondary: true),
  ];

  // Page.layout() con altura infinita ajusta el soporte al alto real del
  // contenido. No usar Expanded/Spacer vertical aquí: no hay alto máximo.
  // En ventas largas o A4, MultiPage conserva el detalle en páginas sucesivas.
  final charCount = [
    name, legal, ruc, address, region, phone, customer, seller, box, note, footer,
    for (final product in lines) _ticketText(product['name']),
    for (final product in lines) lineDetails(product),
    for (final key in payments.keys) _ticketText(key),
  ].fold<int>(0, (sum, text) => sum + text.length);
  final useRoll = !a4 && lines.length <= 40 && charCount <= 3000;
  if (useRoll) {
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat(rollWidth, double.infinity),
      margin: pw.EdgeInsets.all(margin),
      build: (_) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: content(),
      ),
    ));
  } else {
    pdf.addPage(pw.MultiPage(
      pageFormat: a4
          ? PdfPageFormat.a4
          : PdfPageFormat(rollWidth, 250 * PdfPageFormat.mm),
      margin: pw.EdgeInsets.all(margin),
      maxPages: 500,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      build: (_) => content(),
    ));
  }
  return pdf.save();
}

Future<Uint8List> document(
  Data company,
  List<Data> list, {
  Data? sale,
  Data? printer,
}) async {
  if (sale != null) return isCreditSale(sale) ? creditPdfBytes(sale) : _saleTicketPdf(company, sale, printer);
  final pdf = await _newPdf();
  final logo = _pdfImage(company['image']);
  final families = <String, List<Data>>{};
  for (final p in list) {
    families.putIfAbsent(productGroup(p), () => <Data>[]).add(p);
  }
  final photos = {for (final p in list) p: _pdfImage(p['image'], compress: true)};
  String validHex(dynamic v, String fallback) {
    final raw = v.toString().trim();
    return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(raw) ? raw : fallback;
  }
  final ink = PdfColor.fromHex(validHex(company['catalogPrimary'], switch (company['catalogColor']) {
      'Azul' => '#2563eb',
      'Celeste' => '#0284c7',
      'Negro' => '#111827',
      _ => '#14264b',
    }));
  final accent = PdfColor.fromHex(validHex(company['catalogAccent'], '#2563eb'));
  final grid = company['catalogLayout'] == 'Tarjetas';
  final minimal = company['catalogLayout'] == 'Compacto';
  final groups = families.values.toList();
  pw.Widget prices(List<Data> family) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    for (final p in family) pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Row(children: [
      pw.Expanded(child: pw.Text([productPresentation(p), '${p['unit'] ?? ''}'].where((v) => v.isNotEmpty).join(' · '), style: const pw.TextStyle(fontSize: 9))),
      pw.Text(money(cents(p['price'])), style: pw.TextStyle(color: accent, fontWeight: pw.FontWeight.bold)),
    ])),
  ]);
  final blocks = <List<Data>>[for (final family in groups) for (var i = 0; i < family.length; i += 6) family.skip(i).take(6).toList()];
  pw.Widget tile(List<Data> family) => pw.Container(padding: const pw.EdgeInsets.all(10), decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    if (photos[family.first] != null) pw.Center(child: pw.Image(photos[family.first]!, height: 105, fit: pw.BoxFit.contain)),
    pw.Text('${family.first['name']}', style: pw.TextStyle(color: ink, fontWeight: pw.FontWeight.bold, fontSize: 13)),
    prices(family),
  ]));
  pdf.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, maxPages: 500, margin: const pw.EdgeInsets.all(32),
    build: (_) => [
      pw.Container(padding: const pw.EdgeInsets.all(14), color: minimal ? PdfColors.white : ink, child: pw.Row(children: [
        if (logo != null) ...[pw.Image(logo, width: 48, height: 48, fit: pw.BoxFit.contain), pw.SizedBox(width: 12)],
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('${company['name'] ?? 'Mi negocio'}', style: pw.TextStyle(color: minimal ? ink : PdfColors.white, fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.Text("Catálogo · ${company['phone'] ?? ''}", style: pw.TextStyle(color: minimal ? ink : PdfColors.white)),
        ])),
      ])),
      pw.SizedBox(height: 16),
      if (grid) ...[
        for (var i = 0; i < blocks.length; i += 2) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: tile(blocks[i])), pw.SizedBox(width: 10), pw.Expanded(child: i + 1 < blocks.length ? tile(blocks[i+1]) : pw.SizedBox()),
        ])),
      ] else if (minimal) ...[
        for (final family in blocks) ...[
          pw.Text('${family.first['name']}', style: pw.TextStyle(color: ink, fontWeight: pw.FontWeight.bold)), prices(family), pw.Divider(color: PdfColors.grey300),
        ],
      ] else ...[
        for (final family in blocks) pw.Container(margin: const pw.EdgeInsets.only(bottom: 14), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('${family.first['category'] ?? ''}', style: pw.TextStyle(color: accent, fontSize: 10)),
          pw.Divider(color: accent),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (photos[family.first] != null) ...[pw.Image(photos[family.first]!, width: 145, height: 120, fit: pw.BoxFit.contain), pw.SizedBox(width: 16)],
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text('${family.first['name']}', style: pw.TextStyle(color: ink, fontSize: 19, fontWeight: pw.FontWeight.bold)), prices(family)])),
          ]),
        ])),
      ],
    ]));
  return pdf.save();
}

Future<void> ticket(Data sale, Data printer) async {
  if (isCreditSale(sale)) {
    await Printing.layoutPdf(name: "Credito-${sale['id']}", onLayout: (_) => creditPdfBytes(sale));
    return;
  }
  if (PrinterService.usesBluetooth(printer)) {
    await const PrinterService().write('${printer['bluetoothAddress']}', ThermalTicket(printer).encode(sale));
    return;
  }
  AppFeatures.requirePdf();
  await Printing.layoutPdf(
    name: "Ticket-${sale['id']}", dynamicLayout: false,
    onLayout: (_) => document(sale['company'], [], sale: sale, printer: printer),
  );
}

/// En impresión de sistema las copias y el corte los controla el driver.
Future<void> printSystemTest(Data printer, {Data? company}) async {
  AppFeatures.requirePdf();
  final sale = <String,dynamic>{
    'company': company ?? {'name':appName, 'ticketFooter':'Prueba de impresión'},
    'id':'PRUEBA', 'at':stamp(), 'customer':'Público general',
    'box':'Prueba', 'seller':'Sistema', 'lines': [
      {'name':'Producto de prueba', 'qty':1, 'unit':'Unidad', 'amount':100, 'unitPrice':100}
    ], 'subtotal':100, 'discount':0, 'total':100, 'payments':{'Efectivo':100}
  };
  await ticket(sale, {...printer, 'link':'Sistema'});
}

Future<String?> selectTextFile() async {
  final file = await OwnerPin.instance.picking(() => openFile());
  return file == null ? null : await file.readAsString();
}

const csvFields = [
  'sku',
  'barcode',
  'extraCodes',
  'description',
  'subcategory',
  'offerEnabled',
  'offerPrice',
  'wholesaleEnabled',
  'allowBackorder',
  'name',
  'category',
  'brand',
  'unit',
  'cost',
  'price',
  'stock',
  'min',
  'max',
  'size',
  'color',
  'wholesale',
  'wholesaleMin',
  'expiry',
  'publish',
];
String csvEncode(List<List<dynamic>> rows) => rows
    .map(
      (r) => r
          .map((v) {
            final text = (v ?? '').toString();
            final value =
                RegExp(r'^\s*[=+@-]').hasMatch(text) &&
                    num.tryParse(text) == null
                ? "'$text"
                : text;
            return '"${value.replaceAll('"', '""')}"';
          })
          .join(','),
    )
    .join('\r\n');
String productsCsv(List<Data> products) => csvEncode([
  csvFields,
  ...products.map((p) => csvFields.map((k) => p[k]).toList()),
]);

/// Interpreta filas y campos CSV, incluyendo campos entre comillas.
List<List<String>> parseCsv(String raw) {
  if (raw.length > 2000000) throw const FormatException('CSV demasiado grande');
  raw = raw.replaceFirst('\ufeff', '');
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  bool quoted = false;
  for (int i = 0; i < raw.length; i++) {
    final c = raw[i];
    if (c == '"') {
      if (quoted && i + 1 < raw.length && raw[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (!quoted && c == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (!quoted && (c == '\n' || c == '\r')) {
      if (c == '\r' && i + 1 < raw.length && raw[i + 1] == '\n') i++;
      row.add(field.toString());
      if (row.any((s) => s.trim().isNotEmpty)) rows.add(row);
      row = [];
      field = StringBuffer();
    } else {
      field.write(c);
    }
  }
  if (quoted) throw const FormatException('Comillas sin cerrar');
  row.add(field.toString());
  if (row.any((s) => s.trim().isNotEmpty)) rows.add(row);
  return rows;
}

/// Convierte los registros importados al formato de productos del negocio.
List<Data> parseProducts(String raw, Shop s) {
  final rows = parseCsv(raw);
  if (rows.isEmpty) return [];
  final head = rows.first;
  if (head.toSet().length != head.length ||
      !['sku', 'name', 'price', 'stock'].every(head.contains))
    throw const FormatException('Usa la plantilla exportada de productos.');
  final used = <String>{
    for (final p in s.rows('products')) ...productCodes(p),
    for (final m in s.rows('log')) (m['sku'] ?? '').toString(),
  };
  final result = <Data>[];
  for (final row in rows.skip(1)) {
    if (row.length != head.length)
      throw FormatException('Columnas incorrectas: fila ${result.length + 2}');
    final p = <String, dynamic>{
      'cost': '0',
      'min': '0',
      'category': 'General',
      'brand': 'Sin marca',
      'unit': 'Unidad',
      'publish': 'Sí',
      for (int i = 0; i < head.length; i++)
        if (csvFields.contains(head[i])) head[i]: row[i].trim(),
    };
    if ((p['sku'] ?? '').isEmpty || (p['name'] ?? '').isEmpty)
      throw const FormatException('SKU y nombre obligatorios');
    for (final code in productCodes(p)) {
      if (!used.add(code)) throw FormatException('Código repetido: $code');
    }
    for (final k in [
      'price',
      'offerPrice',
      'cost',
      'min',
      'stock',
      'max',
      'wholesale',
      'wholesaleMin',
    ]) {
      final value = p[k] ?? '';
      if (value == '') {
        p[k] = '0';
        continue;
      }
      final isQty = ['min', 'stock', 'max', 'wholesaleMin'].contains(k);
      if (!(isQty ? quantityPattern : moneyPattern).hasMatch(value))
        throw FormatException('Número inválido: $k');
    }
    if (cents(p['price']) <= 0 ||
        number(p['max']) > 0 && number(p['max']) < number(p['min']) ||
        cents(p['wholesale']) > 0 &&
            (number(p['wholesaleMin']) <= 0 ||
                cents(p['wholesale']) > cents(p['price'])))
      throw const FormatException('Revisa precios y existencias');
    for (final k in ['category', 'brand', 'unit']) {
      if (p[k] == '')
        p[k] = {
          'category': 'General',
          'brand': 'Sin marca',
          'unit': 'Unidad',
        }[k];
    }
    if (p['expiry'] != null &&
        p['expiry'] != '' &&
        DateTime.tryParse(p['expiry']) == null)
      throw const FormatException('Fecha inválida');
    if (p['offerEnabled'] == 'Sí' &&
        (cents(p['offerPrice']) <= 0 ||
            cents(p['offerPrice']) > cents(p['price'])))
      throw const FormatException('Revisa el precio de oferta');
    result.add(p);
  }
  return result;
}

Future<Uint8List> quotePdfBytes(Data q) async {
  final doc = await _newPdf();
  final data = QuotePdfData(q);
  QuotePdfBuilder(data, _pdfImage(data.company['image'])).addTo(doc);
  return doc.save();
}

Future<void> quotePdf(Data q) async {
  final bytes = await quotePdfBytes(q);
  if (kIsWeb) {
    await FileSaver.instance.saveFile(name: "cotizacion-${q['id']}", fileExtension: 'pdf',
      bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
  } else {
    await Printing.sharePdf(bytes: bytes, filename: "cotizacion-${q['id']}.pdf");
  }
}

Future<void> barcodeLabels(List<Data> items, {bool print = false, bool download = false}) async {
  AppFeatures.requirePdf();
  if (items.isEmpty) throw StateError('Registra productos primero');
  final labels = <pw.Widget>[];
  for (final p in items) {
    for (final code in labelCodes(p)) {
      try {
        Barcode.code128().verifyBytes(
          Uint8List.fromList(code.toString().codeUnits),
        );
      } catch (_) {
        throw StateError('Código no compatible con Code 128: $code');
      }
      labels.add(
        pw.Container(
          width: 166,
          height: 90,
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400),
          ),
          child: pw.Column(
            children: [
              // Sin la variante, todas las tallas tendrían la misma etiqueta.
              pw.Text('${p['name']}', maxLines: 1, style: const pw.TextStyle(fontSize: 10)),
              if (productPresentation(p).isNotEmpty)
                pw.Text(productPresentation(p), maxLines: 1,
                  style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
              pw.BarcodeWidget(
                barcode: Barcode.code128(),
                data: code,
                width: 148,
                height: 42,
              ),
              pw.Text(money(cents(p['price'])), style: const pw.TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );
    }
  }
  if (labels.isEmpty) throw StateError('No hay códigos compatibles');
  final doc = await _newPdf();
  doc.addPage(
    pw.MultiPage(
      maxPages: 500,
      build: (_) => [pw.Wrap(spacing: 6, runSpacing: 6, children: labels)],
    ),
  );
  final bytes = await doc.save();
  if (print) {
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  } else if (download) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await FileSaver.instance.saveAs(name: 'etiquetas', fileExtension: 'pdf', bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
    } else {
      await FileSaver.instance.saveFile(name: 'etiquetas', fileExtension: 'pdf', bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
    }
  } else {
    await Printing.sharePdf(bytes: bytes, filename: 'etiquetas.pdf');
  }
}

/// PDF del mismo resumen que utiliza la pantalla de cuadre. No modifica la caja.
Future<Uint8List> cashReportPdf(Data v) async {
  final doc = await _newPdf();
  final accent = PdfColor.fromHex('#2454A7');
  final logo = _pdfImage(v['companyLogo']);
  String amount(String key) => v[key] == null ? 'Sin registrar' : money(number(v[key]));
  int method(String key, String m) => number((v[key] as Map?)?[m]).round();
  final kinds = v['methodKinds'] as Map? ?? {};
  final methods = <String>{
    'Efectivo',
    for(final key in ['methodKinds','openingMethods','paymentTotals','collections','methodMoves','expectedMethods','countMethods'])
      ...((v[key] as Map?) ?? {}).keys.map((e) => e.toString()),
  };
  pw.Widget line(String label, String value, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: pw.Text(label, style: pw.TextStyle(fontSize: 10,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal))),
      pw.SizedBox(width: 12),
      pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
    ]),
  );
  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 7),
    child: pw.Text(text, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13, color: accent)),
  );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (ctx) => pw.Align(alignment: pw.Alignment.centerRight,
      child: pw.Text('$appName · ${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8))),
    build: (_) => [
      pw.Container(width: double.infinity, padding: const pw.EdgeInsets.all(12), decoration: pw.BoxDecoration(
        color: accent, borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (logo != null) pw.Image(logo, width: 48, height: 48, fit: pw.BoxFit.contain),
          pw.Text((v['companyName'] ?? appName).toString(), style: pw.TextStyle(
            fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          pw.SizedBox(height: 4),
          pw.Text(v['end'] == null ? 'Cuadre de turno activo (borrador)' : 'Reporte de cierre de caja',
            style: const pw.TextStyle(color: PdfColors.white)),
          pw.Text('${v['box']} · ${v['start'] ?? ''} — ${v['end'] ?? stamp()}',
            style: const pw.TextStyle(color: PdfColors.white, fontSize: 10)),
        ])),
      heading('Resumen del turno'),
      line('Número de ventas', v['salesCount']?.toString() ?? 'Sin registrar'),
      line('Vendido', amount('total'), bold: true),
      line('Cobrado (ventas y abonos)', amount('income')),
      line('Crédito otorgado', amount('credit')),
      line('Ganancia bruta', amount('grossProfit')),
      line('Gastos operativos', amount('expenses')),
      line('Retiros', amount('withdrawals')),
      line('Ganancia neta estimada', amount('netProfit'), bold: true),
      heading('Cobros por método'),
      pw.Table(
        border: pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300)),
        columnWidths: {0: const pw.FlexColumnWidth(2), 1: const pw.FlexColumnWidth(), 2: const pw.FlexColumnWidth()},
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: [
            for(final label in ['Método','Ventas','Abonos']) pw.Padding(padding: const pw.EdgeInsets.all(7), child: pw.Text(label, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
          ]),
          for(final m in methods) pw.TableRow(children: [
            for(final label in [m, money(method('paymentTotals',m)), money(method('collections',m))])
              pw.Padding(padding: const pw.EdgeInsets.all(7), child: pw.Text(label, style: const pw.TextStyle(fontSize: 10))),
          ]),
        ],
      ),
      heading('Arqueo de efectivo'),
      line('Apertura', amount('opening')),
      line('Efectivo de ventas', amount('cashSales')),
      line('Abonos en efectivo', amount('cashCollections')),
      line('Otros ingresos en efectivo', amount('cashExtraIn')),
      line('Egresos y retiros físicos', amount('cashExtraOut')),
      pw.Divider(),
      line('Efectivo esperado', amount('cash'), bold: true),
      line('Efectivo contado', amount('count'), bold: true),
      line(v['difference'] == null ? 'Diferencia' : number(v['difference']) < 0 ? 'Faltante' : 'Sobrante / diferencia',
        v['difference'] == null ? 'Sin contar' : money(number(v['difference']).abs()), bold: true),
      if(v['remainingCash'] != null) line('Sencillo que queda', amount('remainingCash')),
      if(v['closingWithdrawal'] != null) line('Retiro al cierre', amount('closingWithdrawal')),
      heading('Conciliación digital'),
      for(final m in methods)
        if(m != 'Efectivo' && kinds[m] != 'Efectivo' && kinds[m] != 'Tarjeta' && m.toLowerCase() != 'tarjeta') ...[
          line(m, money(method('expectedMethods',m)), bold: true),
          line('Inicial / cobrado / movimientos', '${money(method('openingMethods',m))} / ${money(method('paymentTotals',m) + method('collections',m))} / ${money(method('methodMoves',m))}'),
          line('Saldo declarado', (v['countMethods'] as Map?)?.containsKey(m) == true ? money(method('countMethods',m)) : 'Sin revisar'),
          if((v['countMethods'] as Map?)?.containsKey(m) == true)
            line('Diferencia', money(method('countMethods',m) - method('expectedMethods',m))),
        ],
      if((v['moves'] as List? ?? []).isNotEmpty) ...[
        heading('Movimientos adicionales'),
        for(final move in (v['moves'] as List))
          line("${move['type'] ?? 'Movimiento'} · ${move['method'] ?? 'Efectivo'} · ${move['note'] ?? ''}", money(number(move['amount']))),
      ],
      if((v['note'] ?? '').toString().trim().isNotEmpty) ...[
        heading('Nota de apertura'), pw.Text(v['note'].toString()),
      ],
      if((v['closingNote'] ?? '').toString().trim().isNotEmpty) ...[
        heading('Nota de cierre'), pw.Text(v['closingNote'].toString()),
      ],
    ],
  ));
  return doc.save();
}

Future<void> cashReport(Data v) async {
  final bytes = await cashReportPdf(v);
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'cuadre-caja.pdf');
}

/// Resumen y detalle de las ventas incluidas en el filtro de reportes.
Future<Uint8List> salesReportPdf(Data company, List<Data> sales, String period) async {
  final summary = SalesSummary.from(sales);
  final doc = await _newPdf();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      pw.Row(children: [if (_pdfImage(company['image']) != null) pw.Padding(padding: const pw.EdgeInsets.only(right: 12), child: pw.Image(_pdfImage(company['image'])!, width: 48, height: 48, fit: pw.BoxFit.contain)), pw.Expanded(child: pw.Text('Reporte de ventas', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#52619A'))))]),
      pw.Text((company['name'] ?? 'Mi negocio').toString()),
      pw.Text(period),
      pw.Divider(),
      for (final item in [
        ('Ventas', money(summary.total)),
        ('Operaciones', '${summary.count}'),
        ('Ganancia bruta estimada', money(summary.profit)),
        ('Ticket promedio', money(summary.average)),
        ('Descuentos', money(summary.discounts)),
      ]) pw.Text('${item.$1}: ${item.$2}'),
      pw.SizedBox(height: 14),
      pw.Text('Cobros registrados al vender', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      for (final e in summary.payments.entries) pw.Text('${e.key}: ${money(e.value)}'),
      pw.SizedBox(height: 14),
      pw.Text('Detalle', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      pw.TableHelper.fromTextArray(headers: ['Operación', 'Fecha', 'Cliente', 'Total'],
        data: [for (final sale in sales) ['${sale['id']}', '${sale['at']}', '${sale['customer']}', money(number(sale['total']))]],
        headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#52619A')),
        headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9)),
    ],
  ));
  return doc.save();
}

Future<void> shareSalesReport(Data company, List<Data> sales, String period) async {
  await Printing.sharePdf(bytes: await salesReportPdf(company, sales, period),
    filename: 'reporte-ventas.pdf');
}

/// Código corto del rótulo. Los antiguos solo tenían un identificador largo.
String shippingLabelCode(Data r) {
  final code = '${r['code'] ?? ''}'.trim();
  if (code.isNotEmpty) return code;
  final id = '${r['id'] ?? ''}';
  return id.length <= 10 ? id : 'ENV-${id.substring(id.length - 6)}';
}

/// Siguiente código correlativo: ROT-0001, ROT-0002…
String nextShippingCode(List<Data> rows) {
  var last = 0;
  for (final r in rows) {
    final n = int.tryParse('${r['code'] ?? ''}'.replaceFirst('ROT-', '')) ?? 0;
    if (n > last) last = n;
  }
  return 'ROT-${'${last + 1}'.padLeft(4, '0')}';
}

/// Dibuja un rótulo de [width] puntos. [k] agranda o reduce letras y espacios.
pw.Widget _shippingLabel(Data r, double width, double k) {
  String v(String key) => '${r[key] ?? ''}'.trim();
  final contact = r['showContact'] == 'Sí';
  final showDni = r['showDni'] == 'Sí' && v('dni').isNotEmpty;
  // En papeles angostos los datos van uno debajo de otro.
  final narrow = width / k < 290;
  const ink = PdfColors.black;
  pw.TextStyle style(double size, {bool bold = false, PdfColor color = ink}) => pw.TextStyle(
    fontSize: size * k, color: color,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
  pw.Widget gap(double h) => pw.SizedBox(height: h * k);
  pw.Widget pair(String label, String value, {double size = 9.5}) => pw.RichText(
    text: pw.TextSpan(children: [
      pw.TextSpan(text: '$label: ', style: style(size, bold: true)),
      pw.TextSpan(text: value, style: style(size)),
    ]));
  pw.Widget box(pw.Widget child, {PdfColor? fill}) => pw.Container(
    width: double.infinity,
    padding: pw.EdgeInsets.all(6 * k),
    decoration: pw.BoxDecoration(color: fill,
      border: pw.Border.all(color: ink, width: .8 * k),
      borderRadius: pw.BorderRadius.circular(3 * k)),
    child: child);
  pw.Widget field(String label, String value, {bool highlight = false}) => pw.Container(
    padding: highlight ? pw.EdgeInsets.all(4 * k) : pw.EdgeInsets.symmetric(vertical: 4 * k),
    decoration: highlight ? pw.BoxDecoration(color: PdfColors.grey200,
      border: pw.Border.all(color: ink, width: .6 * k),
      borderRadius: pw.BorderRadius.circular(3 * k)) : null,
    child: pw.Column(mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('${label.toUpperCase()}:', style: style(7.5, bold: true, color: PdfColors.grey800)),
        gap(1),
        pw.Text(value.toUpperCase(), style: style(10.5, bold: true)),
      ]));

  final date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(v('at'));
  final shipping = [
    if (v('delivery') == 'Agencia' && v('agency').isNotEmpty)
      field('Agencia de envío', v('agency')),
    if (v('delivery').isNotEmpty)
      field('Modalidad', switch (v('delivery')) {
        'Agencia' => 'En agencia', 'Domicilio' => 'A domicilio', final other => other,
      }),
    if (v('freight').isNotEmpty) field('Flete', v('freight'), highlight: true),
  ];
  final parcel = [
    if (v('packages').isNotEmpty) ('Bultos', v('packages')),
    if (v('weight').isNotEmpty) ('Peso', '${v('weight')} kg'),
    if (v('contents').isNotEmpty) ('Contenido', v('contents')),
  ];
  return pw.Container(
    width: width,
    padding: pw.EdgeInsets.all(8 * k),
    decoration: pw.BoxDecoration(color: PdfColors.white,
      border: pw.Border.all(color: ink, width: 1.4 * k),
      borderRadius: pw.BorderRadius.circular(5 * k)),
    child: pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('RÓTULO DE ENVÍO', style: style(12.5, bold: true)),
            if (date != null) pw.Text('Fecha: ${date[3]}/${date[2]}/${date[1]}', style: style(8.5)),
          ])),
          pw.Container(
            padding: pw.EdgeInsets.symmetric(horizontal: 6 * k, vertical: 4 * k),
            decoration: pw.BoxDecoration(color: PdfColors.grey200,
              border: pw.Border.all(color: ink, width: .8 * k),
              borderRadius: pw.BorderRadius.circular(3 * k)),
            child: pw.Text(shippingLabelCode(r), style: style(9, bold: true))),
        ]),
        gap(5),
        pw.Container(height: .8 * k, color: ink),
        gap(6),
        box(pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            padding: pw.EdgeInsets.symmetric(horizontal: 5 * k, vertical: 2.5 * k),
            decoration: pw.BoxDecoration(color: ink, borderRadius: pw.BorderRadius.circular(2 * k)),
            child: pw.Text('DESTINATARIO (RECIBE)', style: style(7, bold: true, color: PdfColors.white))),
          gap(4),
          pw.Text(v('recipient').toUpperCase(), style: style(15, bold: true)),
          gap(3),
          if (contact && v('phone').isNotEmpty || showDni) ...[
            pw.Wrap(spacing: 12 * k, runSpacing: 2 * k, children: [
              if (contact && v('phone').isNotEmpty) pair('TEL', v('phone')),
              if (showDni) pair('DNI', v('dni')),
            ]),
            gap(3),
          ],
          if (v('city').isNotEmpty) pair('DESTINO', v('city').toUpperCase(), size: 11.5),
          if (v('address').isNotEmpty) ...[gap(2), pair('DIREC', v('address'))],
        ]), fill: PdfColors.grey100),
        if (shipping.isNotEmpty) ...[
          gap(4),
          box(narrow
            ? pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: shipping)
            : pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                for (final (i, item) in shipping.indexed) ...[
                  if (i > 0) pw.SizedBox(width: 8 * k),
                  pw.Expanded(child: item),
                ],
              ])),
        ],
        if (parcel.isNotEmpty) ...[
          gap(4),
          box(pw.Wrap(spacing: 14 * k, runSpacing: 2 * k, children: [
            for (final (label, value) in parcel) pair(label.toUpperCase(), value),
          ])),
        ],
        if (v('fragile') == 'Sí') ...[
          gap(4),
          pw.Container(width: double.infinity, color: ink,
            padding: pw.EdgeInsets.symmetric(vertical: 4 * k),
            alignment: pw.Alignment.center,
            child: pw.Text('FRÁGIL - MANIPULAR CON CUIDADO',
              style: style(10, bold: true, color: PdfColors.white))),
        ],
        if (v('note').isNotEmpty) ...[gap(4), pair('NOTA', v('note'), size: 8.5)],
        gap(5),
        pair('REMITENTE', [v('sender'), if (contact && v('senderPhone').isNotEmpty) 'Tel. ${v('senderPhone')}']
          .where((t) => t.isNotEmpty).join(' - '), size: 8.5),
      ],
    ),
  );
}

Future<Uint8List> shippingLabelPdf(Data r) async {
  final doc = await _newPdf();
  const mm = PdfPageFormat.mm;
  final percent = (double.tryParse('${r['labelWidth'] ?? ''}') ?? 100).clamp(60, 100) / 100;

  if (r['format'] == 'Ticket 80 mm') {
    // Rollo continuo: el alto depende del contenido.
    const margin = 4 * mm;
    doc.addPage(pw.Page(
      pageFormat: const PdfPageFormat(80 * mm, double.infinity),
      margin: const pw.EdgeInsets.all(margin),
      build: (_) => _shippingLabel(r, 80 * mm - margin * 2, .95),
    ));
    return doc.save();
  }

  final format = switch (r['format']) {
    'A4' => PdfPageFormat.a4,
    'A5' => PdfPageFormat.a5,
    'A6' => PdfPageFormat.a6,
    _ => const PdfPageFormat(100 * mm, 150 * mm),
  };
  final large = r['format'] == 'A4' || r['format'] == 'A5';
  final count = r['format'] == 'A4'
      ? (int.tryParse('${r['perPage'] ?? ''}') ?? 1).clamp(1, 4) : 1;
  final margin = (large ? 6 : 4) * mm;
  const cutHeight = 10.0;
  final width = (format.width - margin * 2) * (large ? percent : 1);
  final height = format.height / count - margin * 2 - (count > 1 ? cutHeight : 0);
  // Un solo rótulo aprovecha la hoja; varios se ajustan a su franja.
  double smaller(double a, double b) => a < b ? a : b;
  final k = count == 1
      ? smaller(height / 350, width / 215).clamp(.8, 1.8).toDouble()
      : smaller(height / 272, width / 300).clamp(.6, 1.6).toDouble();

  doc.addPage(pw.Page(
    pageFormat: format,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Column(children: [
      for (var i = 0; i < count; i++)
        pw.Expanded(child: pw.Column(children: [
          pw.Expanded(child: pw.Padding(
            padding: pw.EdgeInsets.all(margin),
            // Si el texto es muy largo se reduce todo el rótulo, nunca se corta.
            child: i > 0 ? pw.SizedBox.expand() : pw.SizedBox.expand(
              child: pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.topCenter,
                child: _shippingLabel(r, width, k))),
          )),
          if (count > 1) pw.SizedBox(height: cutHeight, child: i == count - 1 ? null
            : pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 14),
                child: pw.Row(children: [
                  pw.Text('LÍNEA DE CORTE',
                    style: const pw.TextStyle(fontSize: 5.5, color: PdfColors.grey700)),
                  pw.SizedBox(width: 6),
                  pw.Expanded(child: pw.Divider(height: cutHeight, thickness: .6,
                    color: PdfColors.grey600, borderStyle: pw.BorderStyle.dashed)),
                ]))),
        ])),
    ]),
  ));
  return doc.save();
}

String shippingLabelFile(Data r) => 'Rotulo-${shippingLabelCode(r)}.pdf';

Future<void> shareShippingLabel(Data r) async {
  await Printing.sharePdf(bytes: await shippingLabelPdf(r), filename: shippingLabelFile(r));
}

Future<void> printShippingLabel(Data r) async {
  AppFeatures.requirePdf();
  await Printing.layoutPdf(onLayout: (_) => shippingLabelPdf(r), name: shippingLabelFile(r));
}

Future<void> catalogQr(String link) async {
  final doc = await _newPdf();
  doc.addPage(
    pw.Page(
      build: (_) => pw.Center(
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text(
              'Catálogo de productos',
              style: const pw.TextStyle(fontSize: 22),
            ),
            pw.SizedBox(height: 16),
            pw.BarcodeWidget(
              barcode: Barcode.qrCode(),
              data: link,
              width: 160,
              height: 160,
            ),
            pw.SizedBox(height: 16),
            pw.Text(link),
          ],
        ),
      ),
    ),
  );
  await Printing.sharePdf(bytes: await doc.save(), filename: 'qr-catalogo.pdf');
}

/// Estado de cuenta: solo ventas con saldo pendiente; importes en céntimos.
Future<void> customerStatementPdf(
  Data company,
  Data customer,
  List<Data> sales,
) async {
  final doc = await _newPdf();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 500,
      build: (_) => [
        pw.Text(
          '${company['name']}',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('Estado de cuenta - ${customer['name']}'),
        pw.Text('Fecha: ${date()}'),
        pw.SizedBox(height: 16),
        for (final v in sales)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Text(
              "Venta #${v['id']} | ${v['at']} | Saldo: ${money(number(v['balance']))}",
            ),
          ),
        pw.Divider(),
        pw.Text(
          'Saldo total: ${money(sales.fold<num>(0, (a, v) => a + number(v['balance'])))}',
        ),
      ],
    ),
  );
  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: 'estado-de-cuenta.pdf',
  );
}

Future<Uint8List> creditPdfBytes(Data sale) async {
  final doc = await _newPdf();
  final company = Map<String,dynamic>.from(sale['company'] as Map? ?? {});
  final logo = _pdfImage(company['image']);
  final style = sale['creditTemplate'] ?? 'Clásica';
  final compact = style == 'Minimal';
  final editorial = style == 'Profesional';
  final accent = PdfColor.fromInt(0xff000000 | (number(sale['creditAccent'] ?? 0xff52619a).toInt() & 0xffffff));
  final total = number(sale['total']);
  final balance = number(sale['balance']);
  pw.Widget text(String value, {double size = 10, bool bold = false}) => pw.Text(value, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal));
  pw.Widget amount(String label, num value) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 4), child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [text(label), text(money(value), bold: true)]));
  final header = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    text('CONSTANCIA DE VENTA A CRÉDITO', size: compact ? 14 : 20, bold: true),
    text('CR-${sale['id']} · ${sale['at']}'),
  ]);
  doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.all(compact ? 26 : 36), build: (_) => [
    if (editorial) header,
    pw.Row(children: [if (logo != null) pw.Padding(padding: const pw.EdgeInsets.only(right: 12), child: pw.Image(logo, width: 48, height: 48)), pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [text('${company['name'] ?? 'Mi negocio'}', size: 16, bold: true), for (final k in ['ruc','address','phone']) if ('${company[k] ?? ''}'.isNotEmpty) text('${k == 'ruc' ? 'RUC: ' : ''}${company[k]}')]))]),
    pw.SizedBox(height: 12), pw.Container(height: editorial ? 5 : 2, color: accent), pw.SizedBox(height: 12),
    if (!editorial) header,
    pw.SizedBox(height: 12), text('Cliente: ${sale['customer']}', bold: true), text('Estado: ${balance <= 0 ? 'Pagado' : balance < total ? 'Pago parcial' : 'Pendiente'}'),
    pw.SizedBox(height: 12),
    pw.TableHelper.fromTextArray(headers: ['Producto','Cantidad','Importe'], data: [for (final l in (sale['lines'] as List? ?? [])) ['${l['name']}', '${qty(number(l['qty']))} ${l['unit'] ?? ''}', money(number(l['amount']))]], headerDecoration: pw.BoxDecoration(color: compact ? PdfColors.grey200 : accent), headerStyle: pw.TextStyle(color: compact ? PdfColors.black : PdfColors.white, fontWeight: pw.FontWeight.bold), cellPadding: pw.EdgeInsets.all(compact ? 4 : 8)),
    pw.SizedBox(height: 12),
    if (number(sale['discount']) > 0) amount('Descuento', number(sale['discount'])),
    amount('Total', total), amount('Pagado a la fecha', total - balance),
    pw.Container(padding: const pw.EdgeInsets.all(12), decoration: pw.BoxDecoration(color: PdfColors.grey100, border: pw.Border.all(color: accent)), child: amount('Saldo pendiente', balance)),
    if ('${sale['note'] ?? ''}'.isNotEmpty) text('Observaciones: ${sale['note']}'),
    pw.SizedBox(height: 12), text('${company['ticketFooter'] ?? company['footer'] ?? ''}'),
    text('Documento de control interno. No es una nota de crédito tributaria.', size: 8),
  ]));
  return doc.save();
}

/// Listado comercial informativo; no suma cotizaciones ni anulaciones como ventas.
Future<void> shareCommercialHistory(Data company, List<Data> rows, String period) async {
  final doc = await _newPdf();
  doc.addPage(pw.MultiPage(pageFormat:PdfPageFormat.a4,build:(_)=>[
    pw.Text('Historial comercial',style:pw.TextStyle(fontSize:22,fontWeight:pw.FontWeight.bold)),
    pw.Text('${company['name'] ?? 'Mi negocio'}'),pw.Text(period),pw.SizedBox(height:12),
    pw.TableHelper.fromTextArray(headers:['Tipo','Número','Fecha','Cliente','Importe','Estado'],data:[
      for(final v in rows) ['${v['historyKind']}','${v['id']}','${v['at']}','${v['customer'] ?? ''}',money(v['total']),
        '${v['historyKind']=='Cotizaciones' ? v['status'] : v['voided']==true ? 'Anulada' : isCreditSale(v) ? (number(v['balance'])>0 ? 'Pendiente' : 'Pagado') : 'Registrada'}']
    ],cellStyle:const pw.TextStyle(fontSize:8)),
  ]));
  await Printing.sharePdf(bytes:await doc.save(),filename:'historial-comercial.pdf');
}
