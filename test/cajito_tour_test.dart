import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/shell.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/widgets/cajito_tour.dart';
import 'package:pos_pro/data/store.dart';

Future<Shop> open(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final shop = Shop();
  await tester.pumpWidget(MaterialApp(theme: style(false),
    home: PosShell(shop, () {}, welcome: true)));
  await tester.pumpAndSettle();
  return shop;
}

void main() {
  testWidgets('Señala el botón real, no un título con el mismo texto', (tester) async {
    await open(tester, const Size(390, 844));
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente')); // Escanear
    await tester.pumpAndSettle();
    final card = tester.getRect(find.text('Escanear'));
    expect(card.bottom, lessThan(tester.getRect(find.byTooltip('Escanear')).top));
  });

  for (final size in const [Size(320, 640), Size(390, 844), Size(1280, 800)]) {
    testWidgets('Cajita recorre toda la aplicación en ${size.width.round()} px', (tester) async {
      final shop = await open(tester, size);
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      for (var i = 1; i < tourStops.length; i++) {
        expect(find.text(tourStops[i].title), findsWidgets);
        expect(tester.takeException(), isNull);
        if (i < tourStops.length - 1) {
          await tester.tap(find.text('Siguiente'));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(CajitoTour), findsNothing);
      expect(needsTour(shop), isFalse);
      expect(shop.rows('products'), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  test('No interrumpe a quien ya trabaja', () {
    expect(needsTour(Shop()), isTrue);
    expect(needsTour(Shop()..rows('sales').add({'id': 1})), isFalse);
  });
}
