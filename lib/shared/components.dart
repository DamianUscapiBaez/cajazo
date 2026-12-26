// GUÍA DE MANTENIMIENTO: Atajos de composición usados por los módulos del shell.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

import 'widgets/app_card.dart';

/// Título de una sección dentro de una pantalla o tarjeta.
Widget section(String text) => Builder(
  builder: (context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  ),
);
Widget stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final w in children)
      Padding(padding: const EdgeInsets.only(bottom: 12), child: w),
  ],
);
Widget panel(List<Widget> children) => AppCard(
  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
  child: stack(children),
);
Widget action(String name, IconData icon, VoidCallback fn) => FilledButton.icon(
  onPressed: fn,
  icon: Icon(icon, size: 19),
  label: Text(name),
);

/// Página estándar: mismo ancho, márgenes y separación en móvil, tablet y Web.
/// El título ya aparece en la barra superior; [showTitle] solo se usa fuera del shell.
Widget sheet(String title, List<Widget> items,
    {Widget? button, String? detail, bool showTitle = false}) => LayoutBuilder(
  builder: (context, bounds) {
    final theme = Theme.of(context);
    final heading = <Widget>[
      if (showTitle) Text(title, style: theme.textTheme.headlineSmall),
      if (detail != null)
        Text(detail, style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant)),
    ];
    return ListView(
      primary: false,
      padding: AppSpace.margins(bounds.maxWidth),
      children: [
        if (heading.isNotEmpty || button != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.lg),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                if (heading.isNotEmpty)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: heading,
                  ),
                ?button,
              ],
            ),
          ),
        for (final item in items)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: item),
      ],
    );
  },
);
Widget tiles(List<Widget> items, {int max = 4, double min = 136}) =>
    LayoutBuilder(
      builder: (_, b) {
        final n = ((b.maxWidth + 12) / (min + 12)).floor().clamp(1, max);
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(width: (b.maxWidth - 12 * (n - 1)) / n, child: item),
          ],
        );
      },
    );

/// Botón «Ver más» para listas largas. Devuelve vacío si ya se muestra todo.
Widget showMore(int total, int limit, VoidCallback onMore) => total <= limit
    ? const SizedBox.shrink()
    : Center(child: OutlinedButton.icon(
        onPressed: onMore,
        icon: const Icon(Icons.expand_more_rounded),
        label: Text('Ver más · ${total - limit} restantes'),
      ));
