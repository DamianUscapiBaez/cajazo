import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/features/account/screens/welcome.dart';

void main() {
  for (final online in [true, false]) {
    testWidgets('Siempre se puede entrar como invitado (cuentas: $online)', (tester) async {
      tester.view..physicalSize = const Size(320, 640)..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var entered = false;
      await tester.pumpWidget(MaterialApp(home: WelcomeScreen(online: online,
        onGuest: () async => entered = true)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final button = find.text(online ? 'Entrar como invitado' : 'Empezar a vender');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(entered, isTrue);
    });
  }
}
