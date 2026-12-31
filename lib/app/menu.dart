// Módulos de la aplicación. La posición es el identificador de página: no reordenar.
import 'package:flutter/material.dart';

import 'package:pos_pro/shared/widgets/cajita_identity.dart';

const menu = [
  ('Resumen', Icons.dashboard_outlined), // 0
  ('Punto de venta', Icons.point_of_sale_outlined), // 1
  ('Productos', Icons.inventory_2_outlined), // 2
  ('Inventario', Icons.layers_outlined), // 3
  ('Categorías', Icons.category_outlined), // 4
  ('Marcas', Icons.sell_outlined), // 5
  ('Kardex', Icons.swap_vert), // 6
  ('Kardex', Icons.receipt_long_outlined), // 7: ruta histórica de compras
  ('Caja', Icons.wallet_outlined), // 8
  ('Clientes', Icons.people_outline), // 9
  ('Proveedores', Icons.local_shipping_outlined), // 10
  ('Reportes', Icons.insights), // 11
  ('Catálogo', Icons.menu_book_outlined), // 12
  ('Ajustes', Icons.tune), // 13
  ('Alertas', Icons.notifications_outlined), // 14
  ('Cotizaciones', Icons.request_quote_outlined), // 15
  ('Por cobrar', Icons.account_balance_wallet_outlined), // 16
  ('Fotografías', Icons.photo_library_outlined), // 17
  ('Rótulos', Icons.local_shipping_outlined), // 18
  ('Tallas y colores', Icons.palette_outlined), // 19
  ('Unidades de medida', Icons.straighten), // 20
  ('Mi empresa', Icons.business_outlined), // 21
  ('Historial de ventas', Icons.receipt_long_outlined), // 22
  ('Usuarios y vendedores', Icons.people_outline), // 23
  ('Métodos de pago', Icons.payments_outlined), // 24
];

/// Orden del menú lateral; cada grupo empieza en las claves de [railGroups].
const railOrder = [
  1, 22, 0, 8, 15, 16, // Operación
  3, 4, 5, // Inventario
  9, 10, // Contactos
  11, 18, 12, 14, // Gestión
];

const railGroups = {1: 'Operación', 3: 'Inventario', 9: 'Contactos', 11: 'Gestión'};

/// Un color por familia de módulos: ayuda a ubicarse y no cambia entre pantallas.
IconTone menuTone(int page) => page == 14 ? IconTone.danger : IconTone.primary;
