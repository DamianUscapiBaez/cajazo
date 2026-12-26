import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/services/documents/browser_pdf_stub.dart'
    if (dart.library.js_interop) 'package:pos_pro/services/documents/browser_pdf_web.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';

/// Guarda el PDF. En Android la persona elige la carpeta; devuelve false si
/// cancela. No depende de rasterizar el documento.
Future<bool> downloadPdf(Uint8List bytes, String filename) async {
  final name = filename.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final path = await FileSaver.instance.saveAs(name: name, fileExtension: 'pdf',
      bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
    return path != null && path.isNotEmpty;
  }
  await FileSaver.instance.saveFile(name: name, fileExtension: 'pdf',
    bytes: bytes, mimeType: MimeType.custom, customMimeType: 'application/pdf');
  return true;
}

/// Visor de PDF igual para tickets, cotizaciones, catálogo, caja y rótulos.
/// [options] añade una acción propia del documento bajo los botones.
class DocumentPreview extends StatefulWidget {
  final Future<Uint8List> Function() generate;
  final String filename;
  final Widget? options;
  const DocumentPreview({super.key, required this.generate, required this.filename, this.options});

  @override
  State<DocumentPreview> createState() => _DocumentPreviewState();
}

class _DocumentPreviewState extends State<DocumentPreview> {
  late Future<Uint8List> _bytes = AppFeatures.pdfAvailable
      ? widget.generate() : Future.value(Uint8List(0));
  bool working = false;

  Future<void> _perform(Future<void> Function() work, String failure) async {
    if (working) return;
    setState(() => working = true);
    try {
      await work();
    } catch (_) {
      if (mounted) showNotice(context, failure);
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Widget _actions(Uint8List bytes) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(top: false, child: Center(heightFactor: 1, child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ButtonPair(
              minWidth: 300,
              secondary: OutlinedButton.icon(
                onPressed: working ? null : () => _perform(() async {
                  if (await downloadPdf(bytes, widget.filename) && mounted) {
                    showNotice(context, 'Se guardó ${widget.filename}');
                  }
                }, 'No se pudo descargar el PDF. Intenta nuevamente.'),
                icon: const Icon(Icons.download_outlined), label: const Text('Descargar')),
              primary: FilledButton.icon(
                onPressed: working ? null : () => _perform(
                  () => Printing.layoutPdf(onLayout: (_) => bytes, name: widget.filename),
                  'No se pudo imprimir. Descarga el PDF e imprímelo.'),
                icon: const Icon(Icons.print_outlined), label: const Text('Imprimir')),
            ),
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              if (kIsWeb)
                TextButton.icon(
                  onPressed: () {
                    try { openBrowserPdf(bytes); } catch (_) {
                      showNotice(context, 'No se abrió el visor. Usa Descargar.');
                    }
                  },
                  icon: const Icon(Icons.open_in_new), label: const Text('Abrir en el navegador'))
              else
                TextButton.icon(
                  onPressed: working ? null : () => _perform(
                    () => Printing.sharePdf(bytes: bytes, filename: widget.filename),
                    'No se pudo compartir el PDF.'),
                  icon: const Icon(Icons.share_outlined), label: const Text('Compartir')),
              ?widget.options,
            ]),
          ])),
      ))),
    );
  }

  @override
  Widget build(BuildContext context) => !AppFeatures.pdfAvailable
    ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text(AppFeatures.pdfUnavailable)))
    : FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No se pudo generar el documento.'),
          TextButton(onPressed: () => setState(() => _bytes = widget.generate()),
            child: const Text('Reintentar')),
        ]));
      }
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final bytes = snapshot.data!;
      return Column(children: [
        Expanded(child: PdfPreview(
          build: (_) async => bytes,
          // Sin la barra del paquete: los botones son los mismos en toda la app.
          useActions: false, canDebug: false,
          canChangePageFormat: false, canChangeOrientation: false,
          maxPageWidth: 700, pdfFileName: widget.filename,
        )),
        _actions(bytes),
      ]);
    },
  );
}
