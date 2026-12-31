// Centro de etiquetas: agrupa productos y delega escrituras al coordinador.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/barcode_view.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

mixin BarcodesModule on WorkspaceState {
  @override
  Future<void> barcodeCenter() async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => BarcodeCenterScreen(
        shop: s,
        onSave: save,
        onConfirm: confirm,
      ),
    ));
  }
}

class BarcodeCenterScreen extends StatefulWidget {
  final Shop shop;
  final Future<bool> Function(void Function()) onSave;
  final Future<bool> Function(String) onConfirm;
  const BarcodeCenterScreen({super.key, required this.shop,
    required this.onSave, required this.onConfirm});

  @override
  State<BarcodeCenterScreen> createState() => _BarcodeCenterScreenState();
}

class _BarcodeCenterScreenState extends State<BarcodeCenterScreen> {
  final selected = <String>{};
  String query = '';
  String? category;
  bool busy = false;

  String id(Data p) => p['sku'].toString();
  String categoryOf(Data p) {
    final value = (p['category'] ?? '').toString().trim();
    return value.isEmpty ? 'Sin categoría' : value;
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) showNotice(context, 'No se completó · ${errorText(error)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void selectGroup(List<Data> rows, bool checked) {
    setState(() {
      final ids = rows.where((p) => labelCodes(p).isNotEmpty).map(id);
      if (checked) {
        selected.addAll(ids);
      } else {
        selected.removeAll(ids);
      }
    });
  }

  Future<void> createCodes(List<Data> rows, {bool alternate = false}) =>
    perform(() async {
      if (!await widget.onConfirm(alternate
          ? '¿Generar código alternativo?'
          : '¿Generar los códigos principales faltantes?')) return;
      if (!mounted) return;
      if (!await widget.onSave(() {
        for (final p in rows) {
          final current = widget.shop.product(id(p));
          if (current == null || current['archived'] == true) continue;
          if ((current['barcode'] ?? '').toString().trim().isEmpty) {
            current['barcode'] = widget.shop.newBarcode();
          } else if (alternate) {
            current['extraCodes'] = [
              ...extraCodes(current), widget.shop.newBarcode(),
            ].join('; ');
          }
        }
      })) throw StateError('No se guardaron los códigos');
    });

  Widget groupHeader(MapEntry<String, List<Data>> group) {
    final ready = group.value.where((p) => labelCodes(p).isNotEmpty).toList();
    return Padding(padding: const EdgeInsets.only(top: 20, bottom: 4), child: Row(children: [
      Checkbox(value: ready.isNotEmpty && ready.every((p) => selected.contains(id(p))),
        onChanged: busy || ready.isEmpty ? null : (v) => selectGroup(group.value, v == true)),
      const SizedBox(width: 4),
      Expanded(child: Text(group.key, style: Theme.of(context).textTheme.titleMedium)),
      Text(plural(group.value.length, 'producto'),
        style: Theme.of(context).textTheme.bodySmall),
    ]));
  }

  Widget productRow(Data p) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final codes = labelCodes(p);
    final checked = selected.contains(id(p));
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(productDisplayName(p), maxLines: 2, overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
      if (codes.length > 1) Text('${codes.length} códigos', style: theme.textTheme.bodySmall),
    ]);
    final code = codes.isEmpty
        ? OutlinedButton.icon(onPressed: busy ? null : () => createCodes([p]),
            icon: const Icon(Icons.add), label: const Text('Generar código'))
        : InkWell(borderRadius: BorderRadius.circular(12),
            onTap: () => openCode(p), child: BarcodeView(codes.first));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: checked ? cs.primary : cs.outlineVariant, width: checked ? 2 : 1)),
      child: Padding(padding: const EdgeInsets.fromLTRB(4, 8, 12, 12),
        child: LayoutBuilder(builder: (_, box) {
          final check = Checkbox(value: checked,
            onChanged: busy || codes.isEmpty ? null : (v) => selectGroup([p], v == true));
          if (box.maxWidth >= 640) {
            return Row(children: [check, const SizedBox(width: 4), Expanded(child: title),
              const SizedBox(width: 16), SizedBox(width: 280, child: code)]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [check, const SizedBox(width: 4), Expanded(child: title)]),
            const SizedBox(height: 4),
            Padding(padding: const EdgeInsets.only(left: 8), child: code),
          ]);
        })));
  }

  /// Código en grande, para leerlo con otro celular o una pistola.
  Future<void> openCode(Data p) => showDialog<void>(context: context, builder: (ctx) {
    final theme = Theme.of(ctx);
    return Dialog(insetPadding: const EdgeInsets.all(16), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(productDisplayName(p), style: theme.textTheme.titleLarge)),
            IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close)),
          ]),
          for (final code in labelCodes(p)) ...[
            const SizedBox(height: 12),
            BarcodeView(code, height: 130, large: true),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              icon: const Icon(Icons.copy_outlined), label: const Text('Copiar número'))),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () { Navigator.pop(ctx); createCodes([p], alternate: true); },
            icon: const Icon(Icons.add), label: const Text('Agregar otro código')),
        ]))));
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = widget.shop.rows('products')
        .where((p) => p['archived'] != true).toList();
    final categories = all.map(categoryOf).toSet().toList()..sort();
    final visible = all.where((p) =>
      (category == null || categoryOf(p) == category) &&
      '${productDisplayName(p)} ${p['sku']} ${categoryOf(p)} ${p['subcategory']} ${labelCodes(p).join(' ')}'
          .toLowerCase().contains(query)).toList();
    final groups = <String,List<Data>>{};
    for (final p in visible) {
      groups.putIfAbsent(categoryOf(p), () => []).add(p);
    }
    final chosen = all.where((p) =>
        selected.contains(id(p)) && labelCodes(p).isNotEmpty).toList();
    final selectable = visible.where((p) => labelCodes(p).isNotEmpty).toList();
    final allChecked = selectable.isNotEmpty &&
        selectable.every((p) => selected.contains(id(p)));
    // Una sola lista por partes: con mil productos solo se dibuja lo visible.
    final rows = <Object>[
      for (final group in groups.entries) ...[group, ...group.value],
    ];
    final canOutput = !busy && AppFeatures.pdfAvailable && chosen.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Códigos y etiquetas')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: CustomScrollView(slivers: [
          SliverPadding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Toca un código para verlo en grande. Marca los que quieras imprimir.',
            style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(enabled: !busy, onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
              hintText: 'Buscar producto o código')),
          const SizedBox(height: 12),
          FilterBar(
            options: ['', ...categories],
            selected: category ?? '',
            labelOf: (c) => c.isEmpty ? 'Todas' : c,
            counts: {'': all.length, for (final c in categories)
              c: all.where((p) => categoryOf(p) == c).length},
            onSelected: busy ? null : (c) => setState(() => category = c.isEmpty ? null : c),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: allChecked,
            title: const Text('Seleccionar visibles'),
            onChanged: busy || selectable.isEmpty ? null : (v) => selectGroup(selectable, v == true)),
          Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
            onPressed: busy || !visible.any((p) => (p['barcode'] ?? '').toString().trim().isEmpty)
              ? null : () => createCodes(visible),
            icon: const Icon(Icons.add), label: const Text('Generar códigos faltantes'))),
          if (busy) const LinearProgressIndicator(),
          if (!AppFeatures.pdfAvailable)
            Padding(padding: const EdgeInsets.symmetric(vertical: 12),
              child: InfoNote(AppFeatures.pdfUnavailable)),
          if (visible.isEmpty)
            const Card(child: CajitaEmpty(icon: Icons.qr_code_2,
              title: 'No hay productos que coincidan', detail: 'Cambia la búsqueda o la categoría.')),
        ]))),
          SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (_, index) {
              final item = rows[index];
              return item is MapEntry<String, List<Data>>
                  ? groupHeader(item) : productRow(item as Data);
            })),
        ]),
      ))),
      bottomNavigationBar: Material(
        color: theme.colorScheme.surface,
        shape: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
        child: SafeArea(top: false,
        child: Padding(padding: const EdgeInsets.all(16), child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(child: Text('${plural(chosen.length, 'producto')} · ${chosen.fold<int>(0, (n,p) => n + labelCodes(p).length)} códigos')),
              TextButton(onPressed: busy || selected.isEmpty ? null : () => setState(selected.clear), child: const Text('Limpiar')),
            ]),
            ButtonPair(
              secondary: OutlinedButton.icon(
                onPressed: canOutput ? () => perform(() => barcodeLabels(chosen, download: true)) : null,
                icon: const Icon(Icons.download_outlined), label: const Text('PDF')),
              primary: FilledButton.icon(
                onPressed: canOutput ? () => perform(() => barcodeLabels(chosen, print: true)) : null,
                icon: const Icon(Icons.print_outlined), label: const Text('Imprimir')),
            ),
          ],
        )),
      )),
    );
  }
}
