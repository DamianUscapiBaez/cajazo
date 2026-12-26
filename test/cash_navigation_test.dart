import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/app/widgets/mobile_navbar.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/cash/screens/cash_screen.dart';

void main() {
  testWidgets('Caja móvil tiene un único acceso principal y conserva el turno', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    await tester.pumpWidget(PosProApp(store: shop));
    await tester.pumpAndSettle();

    Finder nav(String label) => find.descendant(
      of: find.byType(MobileNavbar),
      matching: find.text(label),
    );

    // Ajustes conserva las preferencias, pero no duplica Caja.
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Usuarios y vendedores'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cuadre de caja'), findsNothing);
    expect(find.text('Caja'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // El menú emergente no contiene otro acceso a Caja.
    expect(nav('Caja'), findsOneWidget);
    await tester.tap(nav('Menú'));
    await tester.pumpAndSettle();
    final menuSheet = find.byType(BottomSheet);
    expect(menuSheet, findsOneWidget);
    expect(
      find.descendant(of: menuSheet, matching: find.text('Caja')),
      findsNothing,
    );
    expect(
      find.descendant(of: menuSheet, matching: find.text('Categorías')),
      findsOneWidget,
    );
    for (final label in ['Historial de ventas', 'Kardex']) {
      expect(find.descendant(of: menuSheet, matching: find.text(label)), findsNothing);
    }
    Navigator.of(tester.element(menuSheet)).pop();
    await tester.pumpAndSettle();

    // La apertura y el reingreso utilizan la misma ruta y base local.
    await tester.tap(nav('Caja'));
    await tester.pumpAndSettle();
    expect(find.byType(CashScreen), findsOneWidget);
    final open = find.widgetWithText(FilledButton, 'Abrir caja');
    await tester.ensureVisible(open);
    expect(tester.widget<FilledButton>(open).onPressed, isNull);
    final zero = find.text('Sin efectivo · S/ 0.00');
    await tester.ensureVisible(zero);
    await tester.tap(zero);
    await tester.pumpAndSettle();
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(shop.session('Caja principal'), isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar apertura'));
    await tester.pumpAndSettle();
    expect(shop.session('Caja principal'), isNotNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(nav('Caja'));
    await tester.pumpAndSettle();
    expect(find.byType(CashScreen), findsOneWidget);
    expect(find.text('Efectivo esperado en caja'), findsOneWidget);
    expect(find.text('Abrir caja'), findsNothing);
    expect(shop.rows('sessions'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('El menú lateral conserva el acceso a Caja en escritorio', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(PosProApp(store: Shop()));
    await tester.pumpAndSettle();
    expect(find.byType(MobileNavbar), findsNothing);
    await tester.tap(find.byTooltip('Caja'));
    await tester.pumpAndSettle();
    expect(find.byType(CashScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
