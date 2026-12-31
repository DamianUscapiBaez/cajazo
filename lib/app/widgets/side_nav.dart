import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

import '../menu.dart';

/// Menú lateral de tablet y escritorio: solo iconos o con etiquetas.
class SideNav extends StatelessWidget {
  final int page;
  final bool expanded;

  /// Módulos opcionales que están apagados en Ajustes.
  final Set<int> hidden;
  final ValueChanged<int> onNavigate;
  const SideNav({super.key, required this.page, required this.expanded,
    this.hidden = const {}, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      width: expanded ? 232 : 72,
      // La lista pasa por detrás del toldo, igual que el contenido.
      child: Stack(children: [
        Positioned.fill(child: Material(
          color: c.surface,
          shape: Border(right: BorderSide(color: c.outlineVariant)),
          child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(12, 60 + AwningShape.drop + 14, 12, 16),
            children: [
              for (final id in railOrder)
                if (!hidden.contains(id)) ...[
                  if (id != railOrder.first && railGroups.containsKey(id)) _group(c, id),
                  _item(c, id),
                ],
            ],
          ),
        )),
        Positioned(top: 0, left: 0, right: 0, height: 60, child: Material(
          color: c.primaryFixed,
          shape: AwningShape.of(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(children: [
              const CajitaMark(size: 36, onBar: true),
              if (expanded) ...[
                const SizedBox(width: 10),
                Expanded(child: Text(appName, maxLines: 1,
                  style: displayType(22, color: Colors.white))),
              ],
            ]),
          ),
        )),
      ]),
    );
  }

  Widget _group(ColorScheme c, int id) => expanded
      ? Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
          child: Text(railGroups[id]!, style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
        )
      : Divider(height: 17, indent: 8, endIndent: 8, color: c.outlineVariant);

  Widget _item(ColorScheme c, int id) {
    // Productos y compras son vistas de Inventario y Kardex.
    final selected = id == page || id == 3 && const [2, 6, 7].contains(page);
    final ink = selected ? c.onPrimaryFixed : c.onSurfaceVariant;
    final shape = BorderRadius.circular(AppRadius.md);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? c.primaryFixed : Colors.transparent,
        shape: KeyShape(edge: c.primaryFixedDim, depth: selected ? 4 : 0),
        child: Tooltip(
          message: menu[id].$1,
          child: Semantics(
            selected: selected,
            button: true,
            child: InkWell(
              borderRadius: shape,
              hoverColor: c.surfaceContainer,
              focusColor: c.surfaceContainerHigh,
              onTap: () => onNavigate(id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  mainAxisAlignment: expanded
                      ? MainAxisAlignment.start : MainAxisAlignment.center,
                  children: [
                    Icon(menu[id].$2, size: 21, color: ink),
                    if (expanded) ...[
                      const SizedBox(width: 12),
                      Expanded(child: Text(
                        menu[id].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: ink,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w400),
                      )),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
