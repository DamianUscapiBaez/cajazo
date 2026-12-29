// Guiones de las lecciones que se practican en la aplicación real. Los nombres
// de [target] y [fill] son los textos de los botones y campos: si cambias uno
// en su pantalla, cámbialo también aquí. Terminado en * busca el comienzo.
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/cash/repositories/cash_repository.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';

enum GuideKind { tap, look, fill }

class GuideStep {
  final GuideKind kind;
  final String title, text;

  /// Botón que se toca, o parte de la pantalla que se mira.
  final String? target;

  /// Campo y valor que Cajita escribe de ejemplo.
  final Map<String, String> fill;

  /// Sección que se abre antes de este paso.
  final int? page;

  /// Cambio de ejemplo que ocurre antes de este paso.
  final void Function(Shop shop)? act;
  const GuideStep.tap(this.target, this.title, this.text, {this.page, this.act})
      : kind = GuideKind.tap, fill = const {};
  const GuideStep.look(this.target, this.title, this.text, {this.page, this.act})
      : kind = GuideKind.look, fill = const {};
  const GuideStep.write(this.fill, this.title, this.text, {this.page, this.act})
      : kind = GuideKind.fill, target = null;
}

class Guide {
  /// Sección donde empieza y datos inventados con los que se practica.
  final int page;
  final void Function(Shop shop) seed;
  final String done;
  final List<GuideStep> steps;
  const Guide(this.page, this.seed, this.done, this.steps);
}

const _box = 'Caja principal';
Future<bool> _never(void Function() _) async => false;

/// Negocio inventado, solo en memoria.
Shop practiceShop(Guide guide) {
  final shop = Shop(workspace: practiceWorkspace);
  shop.data['company'] = {...shop.data['company'] as Map<String, dynamic>, 'name': 'Tienda de práctica'};
  shop.data['tutorialSeen'] = true;
  guide.seed(shop);
  return shop;
}

void _product(Shop shop, String sku, String name, String cost, String price, num stock) {
  final p = ProductRepository(shop, _never).draft()
    ..addAll({'sku': sku, 'name': name, 'cost': cost, 'price': price, 'min': '2'});
  shop.rows('products').add(p);
  shop.move(p, stock, 'Compra', cost: cents(cost));
}

void _store(Shop shop) {
  _product(shop, 'D1', 'Gaseosa 500 ml', '1.80', '2.50', 24);
  _product(shop, 'D2', 'Arroz 1 kg', '3.90', '4.80', 30);
  _product(shop, 'D3', 'Jabón', '2.10', '3.00', 12);
}

void _openStore(Shop shop) {
  _store(shop);
  CashRepository(shop).open(_box, 5000, {}, '');
  shop.rows('customers').add({'name': 'Rosa', 'status': 'Activo'});
}

void _variants(Shop shop) {
  _store(shop);
  shop.data[variantPreferenceKey('Peso')] = true;
}

void _kardex(Shop shop) {
  _product(shop, 'D1', 'Gaseosa 500 ml', '1.80', '2.50', 24);
  shop.move(shop.product('D1')!, -3, 'Salida', note: 'Se rompieron');
}

void _sale(Shop shop) => shop.sell({'D1': 2}, _box, 'Administrador', 'Público general',
  {'Efectivo': 500}, received: 1000);

const guides = <String, Guide>{
  'vender': Guide(1, _openStore, 'Ya sabes vender y cobrar.', [
    GuideStep.tap('Gaseosa 500 ml', 'Toca el producto', 'Tu cliente pide una gaseosa.'),
    GuideStep.tap('Ver carrito*', 'Abre el carrito', 'Aquí está lo que va llevando.'),
    GuideStep.tap('Añadir unidad', 'Se lleva dos', 'Toca + para agregar otra.'),
    GuideStep.tap('Cobrar', 'Toca Cobrar', 'Ya tienes el total.'),
    GuideStep.tap('S/ 10', 'Te paga en efectivo', 'Te da un billete de S/ 10. Tócalo.'),
    GuideStep.look('Vuelto', 'Mira el vuelto', '$appName ya lo calculó.'),
    GuideStep.tap('Confirmar venta*', 'Confirma la venta', 'El stock se descuenta solo.'),
    GuideStep.tap('Seguir vendiendo', 'Venta lista', 'Vuelve para atender al siguiente.'),
  ]),
  'productos': Guide(3, _store, 'Ya sabes agregar productos.', [
    GuideStep.tap('Nuevo producto', 'Toca Nuevo producto', 'Estás en Inventario.'),
    GuideStep.write({'Nombre': 'Galleta de vainilla'}, 'Ponle nombre', 'Como lo buscan tus clientes.'),
    GuideStep.write({'Costo (S/)': '0.80', 'Precio de venta (S/)': '1.20'},
      'Costo y precio', 'Cuánto te costó y a cuánto lo vendes.'),
    GuideStep.look('Margen por unidad', 'Esto ganas', 'Por cada uno que vendas.'),
    GuideStep.write({'Stock inicial': '24'}, 'Cuántos tienes', 'Se descuentan solos al vender.'),
    GuideStep.tap('Guardar producto', 'Guarda', 'Los demás datos son opcionales.'),
    GuideStep.look('Galleta de vainilla', 'Aquí está', 'Con su precio y lo que te queda.'),
  ]),
  'lotes': Guide(13, _store, 'Ya sabes controlar vencimientos.', [
    GuideStep.look(null, 'Un lote es una compra', 'Cada compra de yogur trae su propia fecha. $appName vende primero lo que vence antes.'),
    GuideStep.tap('Lotes y vencimientos', 'Enciéndelo', 'Una sola vez, en Ajustes.'),
    GuideStep.tap('Nuevo producto', 'Crea el producto', 'Ahora estás en Inventario.', page: 3),
    GuideStep.write({'Nombre': 'Yogur de fresa', 'Costo (S/)': '4.20', 'Precio de venta (S/)': '5.50',
      'Stock inicial': '10'}, 'Sus datos', 'Llegaron 10 yogures.'),
    GuideStep.tap('Controlar por lotes', 'Enciende los lotes', 'Solo para este producto.'),
    GuideStep.tap('Controlar vencimientos', 'Y las fechas', 'Así te avisa antes de que venza.'),
    GuideStep.write({'Nombre o número de lote': 'L-01'}, 'Nombra el lote', 'El número suele venir en el envase.'),
    GuideStep.tap('Fecha de vencimiento', 'Pon la fecha', 'La que dice el envase.'),
    GuideStep.tap('Aceptar', 'Acepta la fecha', 'En esta práctica dejamos la de hoy.'),
    GuideStep.tap('Guardar producto', 'Guarda', 'Queda con su primer lote.'),
    GuideStep.look('Lotes (1)', 'Aquí ves sus lotes', 'Tócalo cuando quieras revisar las fechas.'),
  ]),
  'variantes': Guide(3, _variants, 'Ya sabes crear variantes.', [
    GuideStep.look(null, 'Un producto, varios tamaños', 'El mismo café en 250 g y 500 g. Los tipos se activan en Ajustes, Variantes.'),
    GuideStep.tap('Nuevo producto', 'Crea el primero', 'Empezamos con el de 250 g.'),
    GuideStep.write({'Nombre': 'Café molido'}, 'Ponle nombre', 'Sin el tamaño.'),
    GuideStep.tap('Seleccionar peso', 'Elige el peso', 'Está en Variantes.'),
    GuideStep.tap('250 g', 'Toca 250 g', 'También puedes crear otros.'),
    GuideStep.write({'Costo (S/)': '7.00', 'Precio de venta (S/)': '9.50', 'Stock inicial': '12'},
      'Precio y stock', 'Son solo de este tamaño.'),
    GuideStep.tap('Guardar y agregar otra variante', 'Agrega la otra', 'Guarda esta y abre la siguiente.'),
    GuideStep.tap('Seleccionar peso', 'Elige el otro peso', 'El nombre ya está puesto.'),
    GuideStep.tap('500 g', 'Toca 500 g', 'El tamaño grande.'),
    GuideStep.write({'Costo (S/)': '13.00', 'Precio de venta (S/)': '17.50', 'Stock inicial': '8'},
      'Su propio precio', 'Y su propio stock.'),
    GuideStep.tap('Guardar producto', 'Guarda', 'Los dos quedan unidos.'),
    GuideStep.look('Café molido*', 'Quedan juntos', 'Al vender, tocas Café y eliges el tamaño.'),
  ]),
  'kardex': Guide(3, _kardex, 'Ya sabes revisar el Kardex.', [
    GuideStep.tap('Opciones de producto', 'Toca los tres puntos', 'Cada producto tiene los suyos.'),
    GuideStep.tap('Ver Kardex', 'Toca Ver Kardex', 'Es la historia de ese producto.'),
    GuideStep.look('Compra ·*', 'Lo que entró', 'Compraste 24 gaseosas.'),
    GuideStep.look('Salida ·*', 'Lo que salió', 'Tres se rompieron. Abajo dice el saldo.'),
  ]),
  'caja': Guide(8, _store, 'Ya sabes abrir y cerrar tu caja.', [
    GuideStep.write({'Efectivo inicial': '50.00'}, 'Cuenta tu sencillo', 'El dinero con el que empiezas el día.'),
    GuideStep.tap('Abrir caja', 'Abre la caja', 'Ya puedes vender.'),
    GuideStep.tap('Confirmar apertura', 'Confirma', 'Revisa que el monto esté bien.'),
    GuideStep.look('Efectivo esperado en caja', 'Vendiste S/ 5', 'Se sumó a tus S/ 50. Yape y Plin van aparte.', act: _sale),
    GuideStep.tap('Coincide con el esperado', 'Cuenta al final del día', 'Si tienes lo mismo, toca aquí. Si no, escribe lo que hay.'),
    GuideStep.look('Caja cuadrada', 'Está cuadrada', 'Si falta o sobra, aquí te lo dice.'),
    GuideStep.tap('Cerrar caja', 'Cierra la caja', 'Terminó tu turno.'),
    GuideStep.tap('Confirmar cierre', 'Confirma', 'Queda guardado en el historial.'),
  ]),
  'fiado': Guide(1, _openStore, 'Ya sabes vender fiado y anotar pagos.', [
    GuideStep.tap('Arroz 1 kg', 'Toca el producto', 'Rosa se lleva arroz y paga después.'),
    GuideStep.tap('Ver carrito*', 'Abre el carrito', 'Revisa lo que lleva.'),
    GuideStep.tap('A crédito', 'Toca A crédito', 'En vez de Cobrar.'),
    GuideStep.tap('Seleccionar', 'Elige a tu cliente', 'Con + puedes crear uno nuevo.'),
    GuideStep.tap('Rosa', 'Toca Rosa', 'La deuda queda a su nombre.'),
    GuideStep.tap('Registrar crédito*', 'Regístralo', 'El arroz sale de tu stock.'),
    GuideStep.tap('Seguir vendiendo', 'Listo', 'Ahora Rosa viene a pagarte.'),
    GuideStep.tap('Menú', 'Abre el Menú', 'Ahí ves quién te debe.'),
    GuideStep.tap('Por cobrar', 'Toca Por cobrar', 'Están todas las deudas.'),
    GuideStep.tap('Registrar abono', 'Anota su pago', 'Rosa te da una parte.'),
    GuideStep.write({'Importe (S/)': '3.00'}, 'Cuánto te dio', 'Te paga S/ 3.'),
    GuideStep.tap('Guardar', 'Guarda', 'El dinero entra a tu caja.'),
    GuideStep.look('Pago parcial', 'Le falta el resto', 'Aquí ves cuánto debe todavía.'),
  ]),
  'cotizar': Guide(1, _openStore, 'Ya sabes hacer cotizaciones.', [
    GuideStep.tap('Arroz 1 kg', 'Toca el producto', 'Lo que te están preguntando.'),
    GuideStep.tap('Ver carrito*', 'Abre el carrito', 'Puedes agregar varios.'),
    GuideStep.tap('Cotizar', 'Toca Cotizar', 'No es una venta: tu stock no cambia.'),
    GuideStep.tap('Crear cotización', 'Créala', 'Puedes poner cliente y vigencia.'),
    GuideStep.tap('Menú', 'Abre el Menú', 'Ahí quedan guardadas.'),
    GuideStep.tap('Cotizaciones', 'Toca Cotizaciones', 'Desde ahí la mandas en PDF o la vendes.'),
    GuideStep.look('Pendiente', 'Aquí está', 'Cuando acepten, la conviertes en venta.'),
  ]),
};
