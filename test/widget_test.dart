import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:sembast/sembast_memory.dart';

import 'dart:convert';

import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Shop seed() {
    final s = Shop();
    s.rows('products').add({
      'sku': 'A',
      'barcode': '001',
      'price': '3.50',
      'name': 'Café',
      'stock': '5',
      'min': '3',
      'unit': 'Unidad',
      'cost': '2',
      'category': 'General',
    });
    s.rows('sessions').add({'box': 'Caja principal', 'cash': 100, 'total': 0});
    return s;
  }

  test('Venta mixta, alertas, Kardex y documentos', () async {
    final s = seed();
    final p = s.product('001')!;
    final sale = s.sell(
      {'A': 2},
      'Caja principal',
      'Administrador',
      'Público general',
      {'Yape': 500, 'Efectivo': 200},
    );
    expect(sale['total'], 700);
    expect(s.alerts.length, 1);
    expect(s.rows('sessions').first['cash'], 300);
    expect(s.rows('log').first['balance'], '3');
    s.move(p, 10, 'Entrada');
    expect(s.alerts, isEmpty);
    expect(p['stock'], '13');
    for (final paper in ['58 mm', '80 mm', 'A4']) {
      final bytes = await document(
        s.data['company'],
        [],
        sale: sale,
        printer: {'paper': paper},
      );
      expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    }
    final pdf = await document(s.data['company'], [p]);
    expect(pdf.length, greaterThan(300));
    p['name'] = '<script>';
    expect(htmlShop(s.data['company'], [p]), contains('&lt;script&gt;'));
  });
  test('Persistencia, reversión y conflicto entre ventanas', () async {
    final s = seed();
    s.db = await databaseFactoryMemory.openDatabase('test');
    await s.commit(() => s.move(s.product('A')!, 2, 'Entrada'));
    final restored = await s.readData(s.db!);
    expect(restored['products'][0]['stock'], '7');
    await expectLater(
      s.commit(() {
        s.move(s.product('A')!, 1, 'Entrada');
        s.move(s.product('A')!, -20, 'Salida');
      }),
      throwsStateError,
    );
    expect(s.product('A')!['stock'], '7');
    final other = Shop()..db = s.db;
    await expectLater(other.commit(() {}), throwsStateError);
    await s.db!.close();
  });
  test('Restaurar copia JSON y rechazar datos incompletos', () {
    final s = seed();
    final restored = Shop()..data = decodeBackup(jsonEncode(s.data));
    expect(restored.product('001')!['name'], 'Café');
    expect(() => decodeBackup('{}'), throwsFormatException);
  });
  testWidgets('Cobrar desde el celular y actualizar el saldo', (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = seed();
    await tester.pumpWidget(PosProApp(store: s));
    await tester.pumpAndSettle();
    for (final label in [
      'Añadir',
      'Ver carrito, 1 producto',
      'Cobrar',
      'Exacto',
    ]) {
      final finder = label == 'Añadir'
          ? find.byTooltip(label) : find.text(label);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    final confirm = find.text('Confirmar venta · S/ 3.50');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(s.rows('sales').length, 1);
    expect(s.product('001')!['stock'], '4');
  });
  test('Crédito, abono, mayorista y cotización', () async {
    final s = seed();
    s.rows('customers').add({'name': 'Cliente'});
    final p = s.product('A')!;
    p['wholesale'] = '3';
    p['wholesaleMin'] = '2';
    s.rows('quotes').add({
      'id': 'Q',
      'status': 'Pendiente',
      'cart': {'A': 2.5},
    });
    final v = s.sell(
      {'A': 2.5},
      'Caja principal',
      'Administrador',
      'Cliente',
      {},
      credit: true,
      quoteId: 'Q',
    );
    expect(v['balance'], 750);
    expect(p['stock'], '2.5');
    expect(s.rows('quotes').first['status'], 'Convertida');
    s.collect(v, 'Caja principal', 'Efectivo', 500);
    expect(v['balance'], 250);
    expect(s.session('Caja principal')!['cash'], 600);
    s.cashMove('Caja principal', -100, 'Retiro');
    expect(s.session('Caja principal')!['cash'], 500);
    expect(() => s.collect(v, 'Caja principal', 'Yape', 300), throwsStateError);
  });
  test('Espacios separados y migración de datos', () async {
    final db = await databaseFactoryMemory.openDatabase('workspaces');
    final local = seed()..db = db;
    await local.record.put(db, {'revision': 0, 'json': jsonEncode(local.data)});
    local.data = await local.readData(db);
    await local.commit(() => local.move(local.product('A')!, 1, 'Entrada'));
    final other = Shop(workspace: 'other')..db = db;
    other.data = await other.readData(db);
    expect(other.rows('products'), isEmpty);
    expect((await local.readData(db))['products'][0]['stock'], '6');
    expect((await local.record.get(db))!['json'], isNull);
    await db.close();
  });
  test('CSV importa sin duplicar y catálogo protege etiquetas', () {
    final s = Shop();
    final rows = parseProducts('sku,name,price,stock\nA,Café,4.50,2', s);
    expect(rows.length, 1);
    s.rows('products').add(rows.first);
    expect(
      () => parseProducts('sku,name,price,stock\nA,Café,4.50,2', s),
      throwsFormatException,
    );
    expect(
      csvEncode([
        ['=1+1'],
      ]),
      contains("'=1+1"),
    );
    expect(
      htmlShop(s.data['company'], s.rows('products')),
      contains('Añadir al pedido'),
    );
  });
  test('Estudio local conserva proporción y comprime JPEG', () {
    final original = img.Image(width: 90, height: 150);
    img.fill(original, color: img.ColorRgb8(30, 45, 50));
    final b = processPhoto(
      base64Encode(img.encodePng(original)),
      enhance: true,
    );
    final result = img.decodeJpg(base64Decode(b))!;
    expect(result.width, 90);
    expect(result.height, 150);
    expect(base64Decode(b).length, lessThanOrEqualTo(150 * 1024));
  });
  for (final width in [320, 390, 800, 1280]) {
    testWidgets('Navegación a $width', (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        PosProApp(store: seed()..product('A')!['min'] = '5'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Punto de venta').first, findsOneWidget);
      await tester.tap(find.byTooltip('Alertas').first);
      await tester.pumpAndSettle();
      expect(find.text('Café').first, findsOneWidget);
      await tester.tap(find.byTooltip('Apariencia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Modo oscuro'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.dark,
      );
      await tester.tap(find.byTooltip('Ajustes').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Métodos de pago').first,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Métodos de pago').first);
      await tester.pumpAndSettle();
      expect(find.text('Yape'), findsOneWidget);
    });
  }
}
