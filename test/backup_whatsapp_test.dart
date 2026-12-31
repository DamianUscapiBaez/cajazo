import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/backup/backup_file.dart';
import 'package:pos_pro/services/share/whatsapp.dart';

void main() {
  test('La copia solo se abre con su contraseña y sin cambios', () async {
    final json = jsonEncode({'company': {'name': 'Bodega Ñandú'}, 'sales': List.filled(500, {'total': 1050})});
    final file = await sealBackup(json, 'mi clave larga');
    expect(isSealedBackup(file), isTrue);
    expect(latin1.decode(file).contains('Bodega'), isFalse);
    expect(await openBackup(file, 'mi clave larga'), json);
    await expectLater(openBackup(file, 'otra clave'), throwsA(isA<WrongBackupPassword>()));
    // Datos, cabecera y sello: nada se puede tocar.
    for (final at in [20, 60, file.length - 1]) {
      final changed = file.sublist(0)..[at] ^= 1;
      await expectLater(openBackup(changed, 'mi clave larga'), throwsA(isA<WrongBackupPassword>()));
    }
    // La misma copia nunca produce el mismo archivo.
    expect(await sealBackup(json, 'mi clave larga'), isNot(file));
  });

  test('Una copia JSON anterior no se confunde con una cifrada', () {
    expect(isSealedBackup(utf8.encode(jsonEncode({'products': [], 'sales': [], 'texto': 'x' * 80}))), isFalse);
    expect(backupName('Bodega La Ñusta & Cía.', '2026-12-31'), 'Bodega-La-Nusta-Cia-2026-12-31');
    expect(backupName('', '2026-12-31'), 'Cajita-2026-12-31');
  });

  test('El número de WhatsApp lleva código de país o no se usa', () {
    expect(whatsappNumber('987 654 321'), '51987654321');
    expect(whatsappNumber('+51 987 654 321'), '51987654321');
    expect(whatsappNumber('01 234 5678'), isNull);
    expect(whatsappNumber(''), isNull);
    expect(whatsappUri('Hola & adiós + 1').queryParameters['text'], 'Hola & adiós + 1');
  });

  test('El recordatorio suma solo lo que falta pagar', () {
    final text = debtMessage({'name': 'Mi Bodega'}, 'Rosa', [
      {'at': '2026-12-20 10:00', 'balance': 2050},
      {'at': '2026-12-10 10:00', 'balance': 1000},
      {'at': '2026-12-01 10:00', 'balance': 0},
    ]);
    expect(text, contains('S/ 30.50'));
    expect(text.indexOf('10/12/2026'), lessThan(text.indexOf('20/12/2026')));
    expect(text, isNot(contains('01/12/2026')));
  });

  test('El pedido incluye solo lo bajo comprado a ese proveedor', () {
    final shop = Shop();
    for (final (sku, stock) in [('A', '1'), ('B', '9'), ('C', '1')]) {
      shop.rows('products').add({'sku': sku, 'name': 'Producto $sku', 'stock': stock, 'min': '5'});
    }
    shop.rows('log').addAll([
      {'sku': 'A', 'delta': '3', 'supplier': 'Central'},
      {'sku': 'C', 'delta': '3', 'supplier': 'Otro'},
      {'sku': 'B', 'delta': '3', 'supplier': 'Central'},
      {'sku': 'C', 'delta': '3', 'supplier': 'Central'},
    ]);
    expect(lowStockFrom(shop, 'Central').map((p) => p['sku']), ['A']);
    expect(lowStockFrom(shop, 'Otro').map((p) => p['sku']), ['C']);
  });
}
