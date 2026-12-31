// GUÍA DE MANTENIMIENTO: Interfaz del módulo catalog. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Catálogo en PDF y, cuando exista un dominio, publicación web.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

import 'catalog_pdf_screen.dart';

mixin CatalogSettingsModule on WorkspaceState {
  @override
  Widget catalog() {
    final items = s.rows('products')
        .where((p) => p['publish'] != 'No' && p['archived'] != true)
        .toList();
    if (items.isEmpty) {
      return sheet('Catálogo', [
        Card(child: CajitaEmpty(icon: Icons.menu_book_outlined,
          title: 'Aún no hay productos para mostrar',
          detail: 'Registra productos y deja activo «Mostrar en catálogo».',
          action: FilledButton.icon(onPressed: () => go(2),
            icon: const Icon(Icons.add), label: const Text('Ir a productos')))),
      ]);
    }
    return CatalogPdfView(
      company: s.data['company'] as Data,
      products: items,
      template: QuoteTemplate.parse(s.data['catalogTemplate']),
      accent: number(s.data['catalogAccent'] ?? 0xff52619a).toInt(),
      stockOnly: s.catalogStockOnly,
      onSave: (key, value) => save(() => s.data[key] = value),
      web: AppFeatures.webCatalog ? publicCatalogCard(items) : null,
    );
  }
}
