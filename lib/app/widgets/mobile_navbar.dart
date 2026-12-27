import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

/// Navegación móvil única. Los identificadores pertenecen al router del shell.
class MobileNavbar extends StatelessWidget {
  /// Solo Venta e Inventario. Historial y Caja usan toda la pantalla, igual
  /// que Ajustes, y se sale con la flecha de atrás.
  static const pages = [1, 3];
  final int page;
  final ValueChanged<int> onNavigate;
  final VoidCallback onScan, onMore;

  /// Con el escáner abierto, la tecla del centro pasa a azul oscuro y lo cierra.
  final bool scanning;
  const MobileNavbar({
    super.key,
    required this.page,
    required this.onNavigate,
    required this.onScan,
    required this.onMore,
    this.scanning = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: Border(top: BorderSide(color: colors.outlineVariant)),
      child: SafeArea(
        top: false,
        child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: SizedBox(
          height: 72,
          // En tablet los accesos quedan juntos al centro, al alcance del pulgar.
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final item in const [
                  (3, 'Inventario', Icons.inventory_2_outlined),
                  (22, 'Historial', Icons.receipt_long_outlined),
                  (-1, 'Escanear', Icons.qr_code_scanner_rounded),
                  (8, 'Caja', Icons.wallet_outlined),
                  (-2, 'Menú', Icons.menu_rounded),
                ])
                  Expanded(
                    child: item.$1 == -1
                        ? Center(
                            child: SizedBox.square(
                              dimension: 54,
                              child: Material(
                                color: scanning ? colors.onPrimaryFixed : colors.primaryFixed,
                                shape: KeyShape(radius: 16, edge: colors.primaryFixedDim,
                                  side: scanning ? BorderSide(color: colors.primaryFixed, width: 1.5)
                                      : BorderSide.none),
                                clipBehavior: Clip.antiAlias,
                                child: IconButton(
                                  tooltip: scanning ? 'Cerrar escáner' : item.$2,
                                  onPressed: onScan,
                                  color: scanning ? colors.primaryFixed : colors.onPrimaryFixed,
                                  padding: const EdgeInsets.only(bottom: 4),
                                  icon: Icon(scanning ? Icons.close_rounded : item.$3, size: 27),
                                ),
                              ),
                            ),
                          )
                        : _destination(
                            context,
                            item.$2,
                            item.$3,
                            item.$1 == -2
                                ? !scanning && !pages.contains(page)
                                : page == item.$1,
                            item.$1 == -2 ? onMore : () => onNavigate(item.$1),
                          ),
                  ),
              ],
            ),
          ))),
        )),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    String label,
    IconData icon,
    bool selected,
    VoidCallback tap,
  ) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                curve: Curves.easeOut,
                width: 52,
                height: 30,
                decoration: BoxDecoration(
                  color: selected ? c.primaryFixed : c.primaryFixed.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: selected ? c.onPrimaryFixed : c.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 0,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? c.primary : c.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
