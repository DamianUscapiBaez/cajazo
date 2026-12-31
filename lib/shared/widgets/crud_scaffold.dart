import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

import 'app_ui.dart';
import 'cajita_identity.dart';

/// Cabecera común: ancho natural, una sola búsqueda y un CTA.
class CrudHeader extends StatelessWidget {
  final String title, hint, createLabel;
  final IconData icon;
  final VoidCallback? onCreate;
  final ValueChanged<String> onSearch;
  final TextEditingController? controller;
  final int count;

  /// Filtros: en escritorio van junto al buscador; en celular, debajo.
  final Widget? filters;
  final String? note;
  const CrudHeader({super.key, required this.title, required this.hint,
    required this.createLabel, required this.icon, required this.onCreate,
    required this.onSearch, required this.count, this.controller,
    this.filters, this.note});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final create = FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add), label: Text(createLabel));
    final search = TextField(controller: controller, onChanged: onSearch,
      decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search)));
    // En escritorio el título ya está en la barra superior: no se repite.
    return WideOr(wide: () => PageTools(search: search, filters: filters,
      note: note ?? plural(count, 'registro'), actions: [create]), narrow: () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12, runSpacing: 12, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            ToneIcon(icon), const SizedBox(width: 12),
            Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleLarge),
              Text(plural(count, 'registro'), style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ])),
          ]),
          create,
        ]),
      const SizedBox(height: 16),
      search,
      if (filters != null) ...[const SizedBox(height: 12), filters!],
    ]));
  }
}

/// Contenedor para CRUDs sin Scaffold anidado; el shell conserva navegación.
class CrudScaffold extends StatelessWidget {
  final Widget header;
  final List<Widget> children;
  const CrudScaffold({super.key, required this.header, required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, bounds) {
    return ListView(
      primary: false,
      padding: AppSpace.margins(bounds.maxWidth),
      children: [header, const SizedBox(height: 16),
        for (final child in children)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: child)],
    );
  });
}
