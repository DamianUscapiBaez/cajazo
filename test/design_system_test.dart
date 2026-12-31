import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/menu.dart';
import 'package:pos_pro/app/widgets/side_nav.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/widgets/mobile_navbar.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/range_picker.dart';

/// Negocio con al menos un registro de cada tipo, para dibujar listas reales.
Shop busyShop() {
  final s = Shop();
  s.data['suppliersEnabled'] = true;
  s.data['catalogOn'] = true;
  s.rows('customers').add({'name': 'Bodega con un nombre bastante largo S.A.C.', 'phone': '987654321'});
  s.rows('suppliers').add({'name': 'Distribuidora', 'phone': '987654321'});
  s.rows('products').add({
    'sku': 'A', 'barcode': '001', 'name': 'Café tostado y molido de altura 250 g',
    'price': '1250.50', 'cost': '800', 'stock': '20', 'min': '30',
    'unit': 'Unidad', 'category': 'General',
  });
  s.rows('sessions').add({'box': 'Caja principal', 'cash': 0, 'total': 0, 'start': stamp()});
  s.sell({'A': 1}, 'Caja principal', 'Administrador', 'Público general', {'Efectivo': 125050});
  s.sell({'A': 2}, 'Caja principal', 'Administrador', s.names('customers').first, {}, credit: true);
  s.rows('quotes').add({
    'id': 'Q', 'at': stamp(), 'status': 'Pendiente', 'customer': 'Público general',
    'cart': {'A': 1}, 'total': 125050, 'valid': '',
    'lines': [{'name': 'Café', 'qty': 1, 'amount': 125050}],
  });
  return s;
}

void main() {
  test('Fechas, plurales y errores legibles', () {
    expect(displayStamp('2026-01-31 18:05'), '31/01/2026 18:05');
    expect(displayStamp('2026-01-31'), '31/01/2026');
    expect(displayStamp(null), '—');
    expect(displayStamp('Sin fecha'), 'Sin fecha');
    expect(plural(1, 'producto'), '1 producto');
    expect(plural(3, 'operación', 'operaciones'), '3 operaciones');
    expect(errorText(StateError('Stock insuficiente')), 'Stock insuficiente');
    expect(errorText(Exception('x')), isNot(contains('Exception')));
  });

  for (final width in [800.0, 1366.0]) {
    testWidgets('Todas las pantallas del menú lateral a $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(PosProApp(store: busyShop()));
      await tester.pumpAndSettle();
      for (final id in railOrder) {
        final item = find.descendant(
          of: find.byType(SideNav), matching: find.byTooltip(menu[id].$1));
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: menu[id].$1);
      }
    });
  }

  testWidgets('Los registros son tabla en escritorio y fichas en celular', (tester) async {
    Future<void> show(double width) => tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Center(child: SizedBox(width: width, child: RecordTable(
        columns: const [RecordColumn('Cliente'), RecordColumn('Total', width: 100, end: true)],
        count: 1,
        row: (_) => RecordRow(
          cells: () => const [CellText('Rosa'), CellText('S/ 5.00')],
          compact: () => const ListTile(title: Text('Rosa'), subtitle: Text('ficha'))),
      ))))));
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await show(1000);
    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text('ficha'), findsNothing);
    await show(390);
    expect(find.text('Cliente'), findsNothing);
    expect(find.text('ficha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La tabla pagina y vuelve al inicio al cambiar el filtro', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> show(String filter, int count) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
        RecordTable(columns: const [RecordColumn('Producto')], count: count, resetKey: filter,
          row: (i) => RecordRow(cells: () => [CellText('Fila ${i + 1}')],
            compact: () => Text('Ficha ${i + 1}'))),
      ]))));
      await tester.pumpAndSettle();
    }
    await show('a', 23);
    expect(find.text('Fila 10'), findsOneWidget);
    expect(find.text('Fila 11'), findsNothing);
    expect(find.text('1–10 de 23'), findsOneWidget);
    await tester.tap(find.byTooltip('Página siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Página siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('21–23 de 23'), findsOneWidget);
    await show('a', 12); // Se borraron registros: no queda una página vacía.
    expect(find.text('11–12 de 12'), findsOneWidget);
    await show('b', 12);
    expect(find.text('1–10 de 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // El APK en tablet conserva el formato del celular en ambas posiciones.
  for (final size in const [Size(800, 1280), Size(1280, 800)]) {
    testWidgets('Tablet con el APK en ${size.width.toInt()}', (tester) async {
      AppLayout.touchApp = true;
      addTearDown(() => AppLayout.touchApp = false);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(PosProApp(store: busyShop()));
      await tester.pumpAndSettle();
      expect(find.byType(SideNav), findsNothing);
      for (final name in ['Inventario', 'Historial', 'Caja']) {
        expect(find.byType(MobileNavbar), findsOneWidget);
        await tester.tap(find.descendant(
          of: find.byType(MobileNavbar), matching: find.text(name)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        // Usa toda la pantalla y se sale con la flecha.
        expect(find.byType(MobileNavbar), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.byType(MobileNavbar), findsOneWidget);
    });
  }

  // Con un catálogo grande solo se dibuja lo que está a la vista.
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Mil productos en ${size.width.toInt()}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final shop = Shop();
      shop.rows('products').addAll([for (var i = 0; i < 1000; i++) {
        'sku': 'P$i', 'name': 'Producto $i', 'price': '2', 'cost': '1', 'stock': '5',
        'min': '1', 'unit': 'Unidad', 'category': 'General'}]);
      await tester.pumpWidget(PosProApp(store: shop));
      await tester.pumpAndSettle();
      expect(find.byType(ProductArt).evaluate().length, lessThan(60));
      await tester.tap(find.byTooltip('Añadir').first);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('El rango de fechas es una ventana con atajos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    DateTimeRange? result;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(child: const Text('abrir'),
        onPressed: () async => result = await pickRange(context))))));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.text('Últimos 7 días'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(DateUtils.dateOnly(result!.end), DateUtils.dateOnly(DateTime.now()));
    expect(result!.end.difference(result!.start).inHours, inInclusiveRange(143, 145));
    expect(tester.takeException(), isNull);
  });

  testWidgets('El filtro muestra cantidades y flechas si no entra', (tester) async {
    var picked = '';
    Future<void> show(double width) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox(
        width: width, child: FilterBar(
          options: const ['Todos', 'Con deuda', 'Al día', 'Cotizaciones'], selected: 'Todos',
          counts: const {'Todos': 8, 'Con deuda': 5}, onSelected: (v) => picked = v))))));
      await tester.pumpAndSettle();
    }
    await show(700);
    expect(find.text('5'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    await tester.tap(find.text('Con deuda'));
    expect(picked, 'Con deuda');
    await show(240);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [1280.0, 1920.0]) {
    testWidgets('Inventario, Ajustes y Rótulos sin desbordes a $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(PosProApp(store: busyShop()));
      await tester.pumpAndSettle();
      for (final id in [...railOrder, 13]) {
        final item = find.byTooltip(menu[id].$1).first;
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: menu[id].$1);
      }
    });
  }

  // Celular en horizontal: poco alto y barra lateral compacta.
  testWidgets('Pantallas en horizontal 740 x 360', (tester) async {
    await tester.binding.setSurfaceSize(const Size(740, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(PosProApp(store: busyShop()));
    await tester.pumpAndSettle();
    for (final id in railOrder) {
      final item = find.descendant(
        of: find.byType(SideNav), matching: find.byTooltip(menu[id].$1));
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: menu[id].$1);
    }
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 1.0),
  ]) {
    testWidgets('Celular ${size.width.toInt()} con letra x$scale', (tester) async {
      await tester.binding.setSurfaceSize(size);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(PosProApp(store: busyShop()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Punto de venta');
      for (final label in ['Inventario', 'Historial', 'Caja']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('ButtonPair apila cuando no hay ancho', (tester) async {
    Future<bool> stacked(double width) async {
      await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: width,
        child: ButtonPair(
          primary: FilledButton(onPressed: () {}, child: const Text('Guardar proveedor')),
          secondary: OutlinedButton(onPressed: () {}, child: const Text('Cancelar')))))));
      expect(tester.takeException(), isNull);
      return tester.getTopLeft(find.byType(FilledButton)).dy !=
          tester.getTopLeft(find.byType(OutlinedButton)).dy;
    }
    expect(await stacked(280), isTrue);
    expect(await stacked(480), isFalse);
  });

  testWidgets('Todas las pantallas del menú móvil a 360', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(PosProApp(store: busyShop()));
    await tester.pumpAndSettle();
    for (final label in ['Categorías', 'Marcas', 'Cotizaciones', 'Por cobrar',
      'Clientes', 'Proveedores', 'Catálogo', 'Rótulos', 'Resumen', 'Reportes']) {
      await tester.tap(find.text('Menú'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      final item = find.descendant(of: sheet, matching: find.text(label));
      await tester.scrollUntilVisible(item, 140, scrollable: find.descendant(
        of: sheet, matching: find.byType(Scrollable)).first);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
  });
}
