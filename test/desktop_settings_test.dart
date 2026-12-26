import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/features/settings/screens/company_settings_screen.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';

void main() {
  testWidgets('Empresa conserva menú lateral y guarda el contrato de datos',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    await tester.pumpWidget(PosProApp(store: shop));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    final business = find.text('Datos del negocio');
    await tester.ensureVisible(business);
    await tester.tap(business);
    await tester.pumpAndSettle();
    expect(find.byType(CompanySettingsScreen), findsOneWidget);
    expect(find.byTooltip('Caja'), findsOneWidget);
    Finder field(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is AppInput && w.label == label),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(field('Nombre del negocio'), 'Cajazo test');
    final footer = field('Mensaje personalizado (opcional)');
    await tester.ensureVisible(footer);
    await tester.enterText(footer, 'Gracias por tu preferencia');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(shop.data['company']['name'], 'Cajazo test');
    expect(shop.data['company']['footer'], 'Gracias por tu preferencia');
    expect(shop.data['company']['ticketFooter'], 'Gracias por tu preferencia');
    expect(find.byTooltip('Caja'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
