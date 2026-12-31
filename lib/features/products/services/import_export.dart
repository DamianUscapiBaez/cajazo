// GUÍA DE MANTENIMIENTO: Implementación del servicio import export. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajita | Importación y exportación de productos.
import 'package:flutter/material.dart';

import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/products/services/product_import_service.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';

mixin ImportExportModule on WorkspaceState {
  @override
  Future<void> exportProducts() async {
    if (await ownerAccess(context, detail: 'Para exportar tus productos') && mounted) await _exportProducts();
  }

  Future<void> _exportProducts() => oncePerDay(context, s, 'productos', 'Ya exportaste este archivo hoy. Mañana puedes hacerlo otra vez.', () async {
    final result = await exportFile('productos-${date()}', 'csv', productsCsv(s.rows('products')));
    toast(result);
    return result != exportCancelled;
  });

  /// Lee productos de un archivo y aplica las validaciones de importación.
  @override
  Future<void> importProducts() async {
    if (!await ownerAccess(context, detail: 'Para importar productos') || !mounted) return;
    if (!await allowProduct(context, s, import: true) || !mounted) return;
    final raw = await selectTextFile();
    if (raw == null || !mounted) return;
    final service = ProductImportService(s);
    final result = service.preview(raw);
    if (result.isEmpty) {
      toast('No hay filas de productos');
      return;
    }
    if (!await confirm(
      '¿Importar ${result.length} productos nuevos? Se registrará el stock inicial en Kardex.',
      action: 'Importar',
      icon: Icons.file_upload_outlined,
    ))
      return;
    if (await save(() {
      service.apply(raw);
    }))
      toast('Se importaron ${result.length} productos', tone: NoticeTone.success);
  }
}
