import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:pos_pro/app/widgets/mobile_navbar.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/main.dart';

void main() {
  testWidgets('La navegación no ocupa el cuerpo de la pantalla', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: const Center(child: Text('Contenido visible')),
      bottomNavigationBar: MobileNavbar(page: 0, onNavigate: (p) => selected = p,
        onScan: () {}, onMore: () {}),
    )));
    expect(tester.getSize(find.byType(MobileNavbar)).height, 72);
    expect(tester.getCenter(find.text('Contenido visible')).dy, lessThan(500));
    await tester.tap(find.text('Inventario'));
    expect(selected, 3);
    expect(find.text('Ajustes'), findsNothing);
    await tester.tap(find.text('Historial'));
    expect(selected, 22);
    await tester.tap(find.text('Caja'));
    expect(selected, 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Con el escáner abierto la tecla del centro lo cierra', (tester) async {
    var closed = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      bottomNavigationBar: MobileNavbar(page: 1, scanning: true, onNavigate: (_) {},
        onScan: () => closed = true, onMore: () {}),
    )));
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar escáner'));
    expect(closed, isTrue);
  });

  testWidgets('Historial y Kardex se abren desde sus accesos directos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(PosProApp(store: Shop()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Historial de ventas'), findsOneWidget);
    expect(find.text('Todavía no hay ventas'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    final kardex = find.text('Kardex');
    await tester.ensureVisible(kardex);
    await tester.tap(kardex);
    await tester.pumpAndSettle();
    expect(find.text('Compras'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
