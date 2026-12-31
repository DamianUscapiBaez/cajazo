import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('El PIN no se guarda, frena los intentos y sobrevive a cerrar la app', () async {
    final db = await databaseFactoryMemory.openDatabase('pin');
    addTearDown(db.close);
    var now = DateTime(2026, 12, 29, 12);
    OwnerPin open() => OwnerPin(clock: () => now);
    final pin = open();
    await pin.load(db);
    expect(pin.needed, isFalse);
    final code = await pin.create('4071');
    expect(code, hasLength(8));
    final saved = await stringMapStoreFactory.store('pos_device').record('ownerPin').get(db);
    expect('$saved', isNot(contains('4071')));
    expect('$saved', isNot(contains(code)));

    expect(pin.needed, isFalse, reason: 'recién escrito');
    now = now.add(const Duration(minutes: 4));
    expect(pin.needed, isTrue);
    for (var i = 0; i < 4; i++) {
      expect(await pin.verify('0000'), 'Ese no es el PIN.');
    }
    expect(await pin.verify('0000'), contains('30 segundos'));
    // Ni el correcto entra durante la espera, aunque se reinicie.
    final again = open();
    await again.load(db);
    expect(await again.verify('4071'), contains('Espera'));
    now = now.add(const Duration(seconds: 31));
    expect(await again.verify('0000'), contains('60 segundos'));
    now = now.add(const Duration(seconds: 61));
    expect(await again.verify('4071'), isNull);
    expect(again.needed, isFalse);

    expect(await again.recover('00000000'), isNotNull);
    expect(await again.recover(code), isNull);
    expect(again.isSet, isFalse);
  });

  test('Al volver después de un rato se bloquea solo si se eligió', () async {
    final db = await databaseFactoryMemory.openDatabase('pin-open');
    addTearDown(db.close);
    var now = DateTime(2026, 12, 29, 12);
    final pin = OwnerPin(clock: () => now);
    await pin.load(db);
    await pin.create('4071');
    pin.leave();
    now = now.add(const Duration(minutes: 5));
    pin.comeBack();
    expect(pin.locked, isFalse);
    await pin.askAtOpen(true);
    pin.leave();
    now = now.add(const Duration(seconds: 10));
    pin.comeBack();
    expect(pin.locked, isFalse);
    pin.leave();
    now = now.add(const Duration(minutes: 1));
    pin.comeBack();
    expect(pin.locked, isTrue);
    expect(await pin.verify('4071'), isNull);
    expect(pin.locked, isFalse);
  });

  test('Elegir un archivo no cuenta como salir', () async {
    final db = await databaseFactoryMemory.openDatabase('pin-picker');
    addTearDown(db.close);
    var now = DateTime(2026, 12, 31, 12);
    final pin = OwnerPin(clock: () => now)..inside = true;
    await pin.load(db);
    await pin.create('4071');
    await pin.askAtOpen(true);
    // Android entrega el archivo antes de avisar que la aplicación volvió.
    await pin.picking(() async {
      pin.leave();
      now = now.add(const Duration(minutes: 2));
    });
    pin.comeBack();
    expect(pin.locked, isFalse);
    expect(pin.needed, isFalse);
    // Dejar el selector abierto mucho rato sí pide el PIN.
    await pin.picking(() async {
      pin.leave();
      now = now.add(const Duration(minutes: 10));
    });
    pin.comeBack();
    expect(pin.locked, isTrue);
    // Quien no está en una pantalla del dueño no gana permiso.
    await pin.verify('4071');
    now = now.add(const Duration(minutes: 4));
    pin.inside = false;
    await pin.picking(() async => pin.leave());
    pin.comeBack();
    expect(pin.needed, isTrue);
  });

  test('Rechaza los PIN fáciles', () {
    for (final easy in ['0000', '1234', '4321']) {
      expect(OwnerPin.isWeak(easy), isTrue);
    }
    expect(OwnerPin.isWeak('4071'), isFalse);
  });
}
