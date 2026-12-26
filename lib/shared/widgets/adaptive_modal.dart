// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';

/// Garantiza un alto mínimo útil. Con el teclado abierto o el celular en
/// horizontal el contenido se desplaza; con espacio normal no cambia nada.
Widget _roomy(Widget child) => LayoutBuilder(builder: (_, box) {
  const least = 340.0;
  if (!box.maxHeight.isFinite) return child;
  return SingleChildScrollView(
    primary: false,
    physics: box.maxHeight >= least ? const NeverScrollableScrollPhysics() : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: box.maxHeight >= least ? box.maxHeight : least),
      child: child,
    ),
  );
});

/// En escritorio usa un diálogo compacto; en móvil un modal que respeta teclado y SafeArea.
Future<T?> adaptiveModal<T>(BuildContext context, Widget child, {double maxWidth = 520, bool dismissible = true}) {
  if (AppLayout.desk(context)) {
    return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.symmetric(horizontal: 24,
          vertical: MediaQuery.sizeOf(ctx).height < 500 ? 8 : 24),
        backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: _roomy(child),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    isScrollControlled: true,
    showDragHandle: true,
    sheetAnimationStyle: quickSheet,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _roomy(child),
      ),
    ),
  );
}

