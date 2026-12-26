import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:sembast/sembast_memory.dart';

void seed(Shop shop) {
  shop.rows('products').add({
    'sku': 'A',
    'name': 'Café',
    'price': '10',
    'cost': '4',
    'stock': '5',
    'unit': 'Unidad',
  });
  shop.rows('sessions').add({
    'box': 'Caja principal',
    'cash': 0,
    'total': 0,
  });
}

Data sale(Shop shop, {Map<String, int>? payments}) => shop.sell(
  {'A': 1},
  'Caja principal',
  'Administrador',
  'Público general',
  payments ?? {'Efectivo': 1000},
);

void main() {
  test('Dos equipos pueden repetir el número local, no el ID de operación', () async {
    final a = Shop(), b = Shop();
    seed(a);
    seed(b);
    await a.commit(() => sale(a));
    await b.commit(() => sale(b));
    final first = a.rows('sales').single;
    final second = b.rows('sales').single;
    expect(first['id'], second['id']);
    expect(first['syncId'], matches(RegExp(r'^[a-f0-9]{32}$')));
    expect(first['syncId'], isNot(second['syncId']));
    expect(a.rows('log').single['saleSyncId'], first['syncId']);
    expect(b.rows('log').single['saleSyncId'], second['syncId']);
  });

  test('Venta, stock, caja e identificadores persisten juntos', () async {
    final db = await databaseFactoryMemory.openDatabase('local-integrity');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    await shop.commit(() => seed(shop));
    final payments = {'Efectivo': 1000};
    await shop.commit(() => sale(shop, payments: payments));
    payments['Efectivo'] = 999;
    final reopened = Shop()..db = db;
    reopened.data = await reopened.readData(db);
    final saved = reopened.rows('sales').single;
    expect(saved['payments']['Efectivo'], 1000);
    expect(shop.rows('sales').single['payments']['Efectivo'], 1000);
    expect(saved['syncId'], shop.rows('sales').single['syncId']);
    expect(reopened.rows('log').single['saleSyncId'], saved['syncId']);
    expect(reopened.product('A')!['stock'], '4');
    expect(reopened.session('Caja principal')!['cash'], 1000);

    await expectLater(reopened.commit(() {
      sale(reopened);
      throw StateError('fallo simulado');
    }), throwsStateError);
    expect(reopened.rows('sales').length, 1);
    expect(reopened.rows('log').length, 1);
    expect(reopened.product('A')!['stock'], '4');
    expect(reopened.session('Caja principal')!['cash'], 1000);
    final durable = await reopened.readData(db);
    expect(durable['sales'], hasLength(1));
    expect(durable['log'], hasLength(1));
  });

  test('Restaurar una copia no permite manipular la revisión de la base', () async {
    final db = await databaseFactoryMemory.openDatabase('revision-integrity');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    await shop.commit(() => seed(shop));
    await shop.commit(() => shop.data['revision'] = 900);
    expect(shop.data['revision'], 2);
    expect((await shop.record.get(db))!['revision'], 2);
    final stale = Shop()..db = db;
    await expectLater(stale.commit(() => stale.data['revision'] = 2),
        throwsStateError);
    expect((await shop.record.get(db))!['revision'], 2);
  });

  test('Copia antigua recibe nuevas preferencias sin perder registros', () {
    final shop = Shop();
    seed(shop);
    sale(shop);
    final old = shop.data
      ..remove('brandColor')
      ..remove('multiplePhotosEnabled')
      ..remove('theme');
    final restored = decodeBackup(jsonEncode(old));
    expect(restored['theme'], 'light');
    expect(restored['multiplePhotosEnabled'], false);
    expect(restored['sales'], hasLength(1));
    expect(restored['log'], hasLength(1));
    expect(restored['products'], hasLength(1));
    final partial = Map<String, dynamic>.from(restored)..remove('sales');
    expect(() => decodeBackup(jsonEncode(partial)), throwsFormatException);
  });

  test('Tema claro por defecto y preferencia anterior conservada', () {
    expect(posThemeMode(initialData()['theme']), ThemeMode.light);
    expect(posThemeMode('system'), ThemeMode.system);
    expect(posThemeMode('dark'), ThemeMode.dark);
    expect(posThemeMode('desconocido'), ThemeMode.light);
    expect(style(false).cardTheme.color, Colors.white);
  });
}
