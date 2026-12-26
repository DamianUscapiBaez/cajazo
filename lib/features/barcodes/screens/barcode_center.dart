// Centro de etiquetas: agrupa productos y delega escrituras al coordinador.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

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
    final canOutput = !busy && AppFeatures.pdfAvailable && chosen.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Códigos y etiquetas')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Selecciona los productos que deseas imprimir.',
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
            const Card(child: CajazoEmpty(icon: Icons.qr_code_2,
              title: 'No hay productos que coincidan', detail: 'Cambia la búsqueda o la categoría.')),
          for (final group in groups.entries) Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(child: ExpansionTile(
              key: PageStorageKey(group.key),
              initiallyExpanded: true,
              title: Text(group.key, style: theme.textTheme.titleMedium),
              subtitle: Text(plural(group.value.length, 'producto')),
              leading: Checkbox(
                value: group.value.any((p) => labelCodes(p).isNotEmpty) &&
                  group.value.where((p) => labelCodes(p).isNotEmpty).every((p) => selected.contains(id(p))),
                onChanged: busy || !group.value.any((p) => labelCodes(p).isNotEmpty)
                  ? null : (v) => selectGroup(group.value, v == true),
              ),
              children: [
                for (final p in group.value)
                  CheckboxListTile(
                    value: selected.contains(id(p)),
                    onChanged: busy || labelCodes(p).isEmpty ? null : (v) => selectGroup([p], v == true),
                    title: Text(productDisplayName(p)),
                    subtitle: Text(labelCodes(p).isEmpty ? 'Sin código de barras' : labelCodes(p).join(' · ')),
                    secondary: IconButton(tooltip: 'Generar código',
                      onPressed: busy ? null : () => createCodes([p], alternate: true),
                      icon: const Icon(Icons.add_circle_outline)),
                  ),
              ],
            )),
          ),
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
