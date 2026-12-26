import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';

void main() {
  for (final size in const [Size(320, 640), Size(390, 844), Size(800, 360), Size(1280, 800)]) {
    testWidgets('La confirmación cabe y responde en ${size.width.toInt()} px', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      bool? answer;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        TextButton(
          onPressed: () async => answer = await confirmDialog(context,
            title: '¿Eliminar Distribuidora con un nombre bastante largo?',
            message: 'Esta acción no se puede deshacer.', action: 'Eliminar', danger: true),
          child: const Text('abrir'))))));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Eliminar'));
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(answer, isTrue);
    });
  }

  test('El tono del aviso depende del resultado', () {
    expect(noticeTone('Se creó Arroz'), NoticeTone.success);
    expect(noticeTone('Se actualizó Arroz'), NoticeTone.success);
    expect(noticeTone('Se guardó el rótulo'), NoticeTone.success);
    expect(noticeTone('No se guardó el contacto'), NoticeTone.error);
    expect(noticeTone('Retira el producto del carrito primero'), NoticeTone.info);
  });

  test('Los rótulos llevan un código correlativo', () {
    expect(nextShippingCode([]), 'ROT-0001');
    expect(nextShippingCode([{'code': 'ROT-0009'}, {'id': 'ENV-1'}]), 'ROT-0010');
    expect(shippingLabelCode({'id': 'ENV-1798125960000033'}), 'ENV-000033');
  });
}
