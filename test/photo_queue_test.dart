import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_queue.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/data/store.dart';
import 'package:sembast/sembast_memory.dart';

String sample() {
  final im = img.Image(width: 120, height: 120);
  img.fill(im, color: img.ColorRgb8(240, 240, 240));
  img.fillRect(
    im,
    x1: 39,
    y1: 30,
    x2: 81,
    y2: 90,
    color: img.ColorRgb8(25, 85, 165),
  );
  return base64Encode(img.encodePng(im));
}

void main() {
  test('Aclarar sube la luz y deja el blanco en blanco', () {
    final dark = img.Image(width: 16, height: 16);
    img.fill(dark, color: img.ColorRgb8(60, 60, 60));
    expect(suggestedLight(dark), greaterThan(.8));
    lightenPhoto(dark, 1);
    expect(dark.getPixel(0, 0).r, greaterThan(95));
    final white = img.Image(width: 16, height: 16);
    img.fill(white, color: img.ColorRgb8(255, 255, 255));
    lightenPhoto(white, 1);
    expect(white.getPixel(0, 0).r, 255);
  });

  test('Compresión conserva proporción y limita peso', () {
    final raw = renderPhoto({'source': sample(), 'size': 512});
    final bytes = base64Decode(raw);
    expect(bytes.length, lessThanOrEqualTo(48 * 1024));
    expect(img.decodeJpg(bytes)!.width, 120);
  });
  test('Procesamiento nativo en un isolate', () async {
    final task = launchPhoto({
      'source': sample(),
      'size': 512,
      'background': 'original',
      'enhance': false,
      'tolerance': 25,
    });
    final result = img.decodeJpg(
      base64Decode(await task.result.timeout(const Duration(seconds: 15))),
    )!;
    expect(result.width, 120);
    expect(result.getPixel(60, 60).b, greaterThan(100));
  });
  test('Cola persiste e impide ejecución en modo de prioridad', () async {
    final db = await databaseFactoryMemory.openDatabase('photo-tasks');
    final s = Shop()..db = db;
    final q = PhotoQueue(s);
    q.setAllowed(false);
    await q.load();
    await q.enqueue('A', 'Producto', sample(), {
      'size': 512,
      'background': 'white',
    });
    expect(q.jobs.single['status'], 'pending');
    q.dispose();
    final reopened = PhotoQueue(s);
    reopened.setAllowed(false);
    await reopened.load();
    expect(reopened.jobs.single['sku'], 'A');
    expect(reopened.waiting, 1);
    final other = PhotoQueue(Shop(workspace: 'other')..db = db);
    other.setAllowed(false);
    await other.load();
    expect(other.jobs, isEmpty);
    await reopened.remove(reopened.jobs.single);
    expect(reopened.jobs, isEmpty);
    reopened.dispose();
    other.dispose();
    await db.close();
  });
  test('Outbox de eventos privado y atómico', () async {
    final db = await databaseFactoryMemory.openDatabase('events');
    final s = Shop(workspace: 'owner')..db = db;
    await s.commit(
      () => s.data['realtimeEnabled'] = true,
      event: 'sale.changed',
    );
    final event = (await s.outbox.find(db)).single.value;
    expect(event['workspace'], 'owner');
    expect(event['kind'], 'sale.changed');
    expect(event.containsKey('payload'), false);
    final guest = Shop()..db = db;
    await guest.commit(
      () => guest.data['realtimeEnabled'] = true,
      event: 'sale.changed',
    );
    expect((await s.outbox.find(db)).length, 1);
    await db.close();
  });
  testWidgets('Bienvenida e ingreso como invitado', (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = Shop();
    await tester.pumpWidget(PosProApp(store: store, showWelcome: true));
    await tester.pumpAndSettle();
    // Sin nube configurada no se ofrecen cuentas.
    expect(find.text('Continuar con Google'), findsNothing);
    final guest = find.text('Empezar a vender');
    await tester.ensureVisible(guest);
    await tester.tap(guest);
    await tester.pumpAndSettle();
    expect(store.data['guestAccepted'], true);
    // Antes de vender pide los datos del negocio; el nombre es obligatorio.
    Future<void> press(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await press('Empezar a vender');
    expect(find.text('Escribe el nombre de tu negocio'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Bodega Prueba');
    await press('Empezar a vender');
    expect((store.data['company'] as Map)['name'], 'Bodega Prueba');
    expect(find.text('Punto de venta'), findsOneWidget);
  });
}
