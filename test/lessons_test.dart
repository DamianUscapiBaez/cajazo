import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/menu.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/features/learn/guides.dart';
import 'package:pos_pro/features/learn/lessons.dart';
import 'package:pos_pro/features/learn/screens/lessons_screen.dart';

void main() {
  test('Cada lección se practica o se explica, y lleva a una sección que existe', () {
    expect(lessons.map((l) => l.id).toSet().length, lessons.length);
    for (final l in lessons) {
      expect(l.page, inInclusiveRange(0, menu.length - 1));
      expect(guides.containsKey(l.id), l.steps.isEmpty, reason: l.id);
    }
  });

  for (final lesson in lessons.where((l) => l.steps.isNotEmpty)) {
    testWidgets('La lección ${lesson.id} cabe en un celular angosto', (tester) async {
      tester.view..physicalSize = const Size(320, 640)..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      int? page;
      await tester.pumpWidget(MaterialApp(theme: style(false), home: Builder(builder: (context) => TextButton(
        onPressed: () async => page = await openLesson(context, lesson),
        child: const Text('abrir')))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      for (var i = 0; i < lesson.steps.length - 1; i++) {
        expect(find.text(lesson.steps[i].title), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Siguiente'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Ir a hacerlo'));
      await tester.pumpAndSettle();
      expect(page, lesson.page);
      expect(tester.takeException(), isNull);
    });
  }
}
