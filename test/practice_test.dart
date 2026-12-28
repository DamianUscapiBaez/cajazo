import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/shell.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/features/learn/guides.dart';
import 'package:pos_pro/features/learn/lessons.dart';
import 'package:pos_pro/features/learn/practice.dart';

/// Recorre cada práctica tocando los botones verdaderos. Si alguien cambia el
/// nombre de un botón, aquí se ve en qué paso se pierde Cajito.
void main() {
  final touch = AppLayout.touchApp;
  setUp(() => AppLayout.touchApp = true);
  tearDown(() => AppLayout.touchApp = touch);

  for (final id in guides.keys) {
    testWidgets('La práctica $id llega al final', (tester) async {
      tester.view..physicalSize = const Size(390, 844)..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Object? result = 'abierta';
      await tester.pumpWidget(MaterialApp(theme: style(false), locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (_, child) => PracticeHost(
          app: (shop, redraw, key) => PosShell(shop, redraw, key: key), child: child!),
        home: Builder(builder: (context) => TextButton(
          onPressed: () async => result = await PracticeHost.of(context)!.start(lessonById(id)),
          child: const Text('abrir')))));
      await tester.tap(find.text('abrir'));

      final guide = guides[id]!;
      var seen = '';
      for (var i = 0; i < 1200 && find.text('¡Muy bien!').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull, reason: 'Después de «$seen»');
        expect(find.text('Nos perdimos'), findsNothing, reason: 'Después de «$seen»');
        for (final step in guide.steps) {
          if (step.title != seen && find.text(step.title).evaluate().isNotEmpty) seen = step.title;
        }
        for (final label in const ['Hazlo por mí', 'Siguiente']) {
          final button = find.widgetWithText(label == 'Siguiente' ? FilledButton : TextButton, label);
          if (button.evaluate().isEmpty) continue;
          if (tester.widget<ButtonStyleButton>(button.first).enabled) await tester.tap(button.first);
        }
      }
      expect(find.text('¡Muy bien!'), findsOneWidget, reason: 'Se quedó en «$seen»');
      await tester.tap(find.text('Hacerlo en mi negocio'));
      await tester.pump(const Duration(seconds: 1));
      expect(result, lessonById(id).page);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
  }
}
