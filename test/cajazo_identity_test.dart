import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Identidad Cajazo adaptable (oscuro: $dark)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(dark),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(children: [
              CajazoMark(),
              CajazoIntro(icon: Icons.inventory_2_outlined,
                title: 'Control de productos',
                detail: 'Gestiona tus productos y existencias',
                tone: IconTone.aqua),
              CajazoEmpty(icon: Icons.shopping_cart_outlined, title: 'Carrito vacío'),
            ]),
          ),
        ),
      ));
      expect(find.byType(CajazoMark), findsOneWidget);
      expect(find.text('Control de productos'), findsOneWidget);
      expect(find.text('Carrito vacío'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
