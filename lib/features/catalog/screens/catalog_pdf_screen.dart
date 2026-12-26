// Diseña y comparte el catálogo en PDF, sin depender de una cuenta ni de red.
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/credit/widgets/document_color_picker.dart';
import 'package:pos_pro/features/credit/widgets/quote_template_picker.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';

/// Valor de `catalogLayout` que entiende el generador del PDF.
String catalogLayout(QuoteTemplate t) => switch (t) {
  QuoteTemplate.executive => 'Tarjetas',
  QuoteTemplate.compact => 'Compacto',
  QuoteTemplate.editorial => 'Lista',
};

/// Misma presentación que «Diseño del PDF» en Cotizaciones. El diseño elegido
/// se guarda con [onSave]; la selección de categorías solo dura en pantalla.
class CatalogPdfView extends StatefulWidget {
  final Data company;
  final List<Data> products;
  final QuoteTemplate template;
  final int accent;
  final bool stockOnly;
  final Future<void> Function(String key, Object value) onSave;

  /// Tarjeta de publicación web, solo cuando está activada.
  final Widget? web;
  const CatalogPdfView({super.key, required this.company, required this.products,
    required this.template, required this.accent, required this.stockOnly, required this.onSave, this.web});

  @override
  State<CatalogPdfView> createState() => _CatalogPdfViewState();
}

class _CatalogPdfViewState extends State<CatalogPdfView> {
  final hex = TextEditingController();
  final excluded = <String>{};
  late bool custom = !quoteColors.contains(widget.accent);
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (custom) hex.text = hexOf(widget.accent);
  }

  @override
  void dispose() { hex.dispose(); super.dispose(); }

  String hexOf(int color) =>
      '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  int? parse(String text) {
    final raw = text.trim().replaceFirst('#', '');
    return RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(raw)
        ? 0xff000000 | int.parse(raw, radix: 16) : null;
  }

  // El texto del PDF usa este color: debe leerse sobre papel blanco.
  bool darkEnough(int color) => Color(color).computeLuminance() <= .183;

  String? get hexError {
    final color = parse(hex.text);
    if (color == null) return 'Usa seis dígitos, por ejemplo #14264B';
    return darkEnough(color) ? null : 'Elige un tono más oscuro';
  }

  String categoryOf(Data p) {
    final name = '${p['category'] ?? ''}'.trim();
    return name.isEmpty ? 'Sin categoría' : name;
  }

  List<Data> get visible => widget.products.where((p) =>
    !excluded.contains(categoryOf(p)) && (!widget.stockOnly || number(p['stock']) > 0)).toList();

  Future<Uint8List> makePdf() => document({
    ...widget.company,
    'catalogLayout': catalogLayout(widget.template),
    'catalogPrimary': hexOf(widget.accent),
    'catalogAccent': hexOf(widget.accent),
  }, visible);

  void notify(String text) {
    if (mounted) showNotice(context, text);
  }

  void preview() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(
    appBar: AppBar(title: const Text('Catálogo')),
    body: SafeArea(child: DocumentPreview(generate: makePdf, filename: 'catalogo.pdf')),
  )));

  Future<void> export({required bool share}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      // Espera un frame para que se vea el progreso antes de armar el PDF.
      await WidgetsBinding.instance.endOfFrame;
      final bytes = await makePdf();
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: 'catalogo.pdf');
        return;
      }
      final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      final path = android
          ? await FileSaver.instance.saveAs(name: 'catalogo', fileExtension: 'pdf',
              bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf')
          : await FileSaver.instance.saveFile(name: 'catalogo', fileExtension: 'pdf',
              bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
      notify(path == null || path.isEmpty ? 'Descarga cancelada' : 'Catálogo guardado');
    } catch (_) {
      notify('No se pudo generar o compartir el PDF. Intenta con menos productos.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Miniaturas dibujadas: se ven al instante, sin generar tres PDF al abrir.
  Widget thumbnail(QuoteTemplate t) {
    const line = QuoteTemplatePicker.line;
    final accent = Color(widget.accent);
    final photo = paperInk.withValues(alpha: .16);
    Widget tile() => Expanded(child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(border: Border.all(color: photo), borderRadius: BorderRadius.circular(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: ColoredBox(color: photo)),
        const SizedBox(height: 3), line(20),
        const SizedBox(height: 2), line(12, color: accent),
      ])));
    Widget tiles() => Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [tile(), const SizedBox(width: 5), tile()]));
    return QuoteTemplatePicker.frame(switch (t) {
      QuoteTemplate.executive => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 15, color: accent), const SizedBox(height: 6),
        tiles(), const SizedBox(height: 5), tiles(),
      ]),
      QuoteTemplate.compact => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        line(32, height: 6, color: accent), const SizedBox(height: 4), line(46),
        const SizedBox(height: 4),
        for (var i = 0; i < 6; i++) ...[const SizedBox(height: 7),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [line(38), line(13, color: accent)])],
      ]),
      QuoteTemplate.editorial => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 15, color: accent),
        for (var i = 0; i < 2; i++) ...[
          const SizedBox(height: 9),
          Row(children: [
            Container(width: 24, height: 24, color: photo), const SizedBox(width: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              line(33, height: 5, color: accent), const SizedBox(height: 4),
              line(28), const SizedBox(height: 4), line(16, color: accent),
            ]),
          ])],
      ]),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final categories = widget.products.map(categoryOf).toSet().toList()..sort();
    final count = visible.length;
    final ready = !busy && count > 0 && AppFeatures.pdfAvailable;
    return sheet('Catálogo', [
      BlockColumns(max: 2, min: 480, spacing: 0, blocks: [
      (1, stack([
      section('Diseño del PDF'),
      panel([
        Text('Tu diseño queda guardado para la próxima vez.', style: muted),
        QuoteTemplatePicker(
          selected: widget.template,
          accent: Color(widget.accent),
          titleBuilder: (t) => switch (t) {
            QuoteTemplate.executive => 'Clásica',
            QuoteTemplate.compact => 'Minimalista',
            QuoteTemplate.editorial => 'Profesional',
          },
          descriptionBuilder: (t) => switch (t) {
            QuoteTemplate.executive => 'Cuadrícula con fotos y precios',
            QuoteTemplate.compact => 'Lista de precios, sin fotos',
            QuoteTemplate.editorial => 'Fotos grandes y categorías',
          },
          previewBuilder: thumbnail,
          onChanged: busy ? null : (t) => widget.onSave('catalogTemplate', t.key),
        ),
        const Text('Color del documento'),
        DocumentColorPicker(
          selected: widget.accent,
          onChanged: busy ? null : (color) {
            setState(() => custom = false);
            widget.onSave('catalogAccent', color);
          },
          onCustom: () => setState(() {
            custom = true;
            if (hex.text.isEmpty) hex.text = hexOf(widget.accent);
          }),
        ),
        if (custom) TextField(
          controller: hex, enabled: !busy,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: 'Color propio',
            hintText: '#14264B', errorText: hexError),
          onChanged: (_) {
            setState(() {});
            if (hexError == null) widget.onSave('catalogAccent', parse(hex.text)!);
          },
        ),
        if (AppFeatures.pdfAvailable)
          OutlinedButton.icon(
            onPressed: ready ? preview : null,
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Ver catálogo'))
        else
          const InfoNote(AppFeatures.pdfUnavailable),
      ]),
      ])),
      (1, stack([
      section('Qué incluir'),
      panel([
        Text('$count de ${plural(widget.products.length, 'producto')}', style: muted),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Solo productos con stock'),
          value: widget.stockOnly,
          onChanged: busy ? null : (v) => widget.onSave('catalogStockOnly', v)),
        if (categories.length > 1)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final name in categories)
              FilterChip(
                label: Text(name),
                selected: !excluded.contains(name),
                onSelected: busy ? null : (v) => setState(() {
                  if (v) { excluded.remove(name); } else { excluded.add(name); }
                })),
          ]),
        if (count == 0) const InfoNote('Ningún producto cumple esta selección.'),
      ]),
      if (busy) const LinearProgressIndicator(),
      ButtonPair(
        primary: FilledButton.icon(
          onPressed: ready ? () => export(share: true) : null,
          icon: const Icon(Icons.share_outlined),
          label: Text(busy ? 'Procesando…' : 'Compartir PDF')),
        secondary: OutlinedButton.icon(
          onPressed: ready ? () => export(share: false) : null,
          icon: const Icon(Icons.download_outlined),
          label: const Text('Descargar PDF'))),
      ])),
      ]),
      ?widget.web,
    ], detail: 'Comparte tus productos con tus clientes');
  }
}
