import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Fotos compartidas se conservan hasta quitar la última referencia', () async {
    final db = await databaseFactoryMemory.openDatabase('media-cleanup');
    final shop = Shop()..db = db;
    const photo = 'AQIDBA==';
    await shop.commit(() {
      shop.data['company']['image'] = photo;
      shop.rows('payments').first['image'] = photo;
    });
    expect(await shop.media.count(db), 1);
    expect((await shop.readData(db))['company']['image'], photo);
    await shop.commit(() => shop.data['company']['image'] = '');
    expect(await shop.media.count(db), 1);
    await shop.commit(() => shop.rows('payments').first['image'] = '');
    expect(await shop.media.count(db), 0);
    await db.close();
  });

  test('Guardar otra cosa no reescribe ni duplica las fotos', () async {
    final db = await databaseFactoryMemory.openDatabase('media-reuse');
    final shop = Shop()..db = db;
    await shop.commit(() => shop.data['company']['image'] = 'AQIDBA==');
    final keys = await shop.media.findKeys(db);
    await shop.commit(() => shop.data['company']['name'] = 'Bodega');
    expect(await shop.media.findKeys(db), keys);
    // También después de cerrar y volver a abrir la app.
    final reopened = Shop()..db = db;
    reopened.data = await reopened.readData(db);
    await reopened.commit(() => reopened.data['company']['name'] = 'Tienda');
    expect(await reopened.media.findKeys(db), keys);
    expect((await reopened.readData(db))['company']['image'], 'AQIDBA==');
    await db.close();
  });

  test('Un guardado fallido restaura todo y conserva la foto', () async {
    final db = await databaseFactoryMemory.openDatabase('media-rollback');
    final shop = Shop()..db = db;
    await shop.commit(() => shop.data['company']['image'] = 'AQIDBA==');
    await expectLater(shop.commit(() {
      shop.data['company']['image'] = 'BQYHCA==';
      shop.rows('customers').add({'name': 'No debe quedar'});
      throw StateError('fallo');
    }), throwsStateError);
    expect(shop.data['company']['image'], 'AQIDBA==');
    expect(shop.rows('customers'), isEmpty);
    // Una foto quitada y vuelta a poner se guarda otra vez.
    await shop.commit(() => shop.data['company']['image'] = '');
    expect(await shop.media.count(db), 0);
    await shop.commit(() => shop.data['company']['image'] = 'AQIDBA==');
    expect(await shop.media.count(db), 1);
    expect((await shop.readData(db))['company']['image'], 'AQIDBA==');
    await db.close();
  });
}
