import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';

Shop seeded() {
  final s = Shop();
  s.rows('products').add({
    'sku': 'A',
    'barcode': '001',
    'extraCodes': '002; 003',
    'name': 'Café',
    'price': '10',
    'cost': '4',
    'stock': '2',
    'min': '1',
    'unit': 'Unidad',
  });
  s.rows('sessions').add({'box': 'Caja principal', 'cash': 0, 'total': 0});
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Generación interna evita códigos existentes y reservados', () async {
    final s = seeded();
    final first = s.newBarcode();
    await s.commit(() => s.rows('products').first['extraCodes'] = '002; 003; $first');
    final second = s.newBarcode(reserved: {first});
    expect(second, isNot(first));
    expect(s.product(first), same(s.product('001')));
    expect(s.product(second), isNull);
    expect(s.names('variantTypes'), contains('Tamaño'));
    expect(s.names('productColors'), contains('Azul'));
  });
  test(
    'Códigos alternativos identifican un producto y rechazan colisiones',
    () async {
      final s = seeded();
      expect(s.product('003'), same(s.product('001')));
      await expectLater(
        s.commit(() => s.rows('products').add({'sku': 'B', 'barcode': '002'})),
        throwsStateError,
      );
      expect(s.rows('products').length, 1);
      expect(
        () => parseProducts('sku,name,price,stock,barcode\nB,Leche,5,1,003', s),
        throwsFormatException,
      );
    },
  );
  test('Ofertas, venta sin stock explícita y reposición', () {
    final s = seeded();
    final p = s.product('A')!;
    p['offerEnabled'] = 'Sí';
    p['offerPrice'] = '8';
    expect(s.unitPrice(p, 1), 800);
    expect(
      () => s.sell(
        {'A': 3},
        'Caja principal',
        'Administrador',
        'Público general',
        {'Efectivo': 2400},
      ),
      throwsStateError,
    );
    p['allowBackorder'] = 'Sí';
    s.sell(
      {'A': 3},
      'Caja principal',
      'Administrador',
      'Público general',
      {'Efectivo': 2400},
    );
    expect(p['stock'], '-1');
    s.move(p, 0.5, 'Entrada');
    expect(p['stock'], '-0.5');
    expect(s.rows('log').first['balance'], '-0.5');
  });
  test('Vencimiento impide venta incluso sin stock', () {
    final s = seeded();
    s.product('A')!['expiry'] = '2000-01-01';
    s.product('A')!['allowBackorder'] = 'Sí';
    expect(
      () => s.sell(
        {'A': 1},
        'Caja principal',
        'Administrador',
        'Público general',
        {'Efectivo': 1000},
      ),
      throwsStateError,
    );
    expect(s.rows('sales'), isEmpty);
    expect(s.product('A')!['stock'], '2');
  });
  test('Copia 1.4 admite campos nuevos sin perder datos', () {
    final s = seeded();
    s.data.remove('units');
    s.data.remove('subcategories');
    s.data.remove('shippingLabels');
    final copy = Shop()..data = decodeBackup(jsonEncode(s.data));
    expect(copy.product('002')!['stock'], '2');
    expect(copy.names('units'), contains('Kg'));
    expect(copy.rows('shippingLabels'), isEmpty);
  });
  test('Rótulo PDF genera documento real', () async {
    final b = await shippingLabelPdf({
      'id': 'ENV-1',
      'sender': 'POS',
      'recipient': 'Juan',
      'city': 'Cusco',
      'address': 'Calle 1',
      'format': '100 × 150 mm',
      'delivery': 'Domicilio',
      'showDni': 'No',
      'showContact': 'Sí',
    });
    expect(ascii.decode(b.take(4).toList()), '%PDF');
  });
}
