import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/cash/repositories/cash_repository.dart';
import 'package:pos_pro/features/cash/screens/cash_screen.dart';

void main() {
  testWidgets('Caja cerrada: muestra el formulario directamente y abre con saldos digitales', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    await tester.pumpWidget(MaterialApp(theme: style(false), home: CashScreen(
      repo: CashRepository(shop), onSave: (change) async { await shop.commit(change); return true; },
    )));
    expect(find.text('Cuadre de caja'), findsOneWidget);
    expect(find.text('Abrir control de caja'), findsNothing);
    expect(find.byTooltip('Administrar puntos de cobro'), findsNothing);
    await tester.tap(find.text('Saldo en otros métodos (opcional)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Efectivo inicial'), '25');
    final yape = find.widgetWithText(TextField, 'Saldo inicial de Yape');
    await tester.ensureVisible(yape);
    await tester.enterText(yape, '50');
    final button = find.widgetWithText(FilledButton, 'Abrir caja');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(shop.session('Caja principal'), isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar apertura'));
    await tester.pumpAndSettle();
    expect(shop.session('Caja principal')!['cash'], 2500);
    expect(shop.expectedMethod(shop.session('Caja principal')!, 'Yape'), 5000);
    expect(find.text('Efectivo esperado en caja'), findsOneWidget);
    expect(find.text('Cobros por método'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cerrar turno vuelve a apertura y conserva historial', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    final repo = CashRepository(shop);
    repo.open('Caja principal', 2500, {}, '');
    await tester.pumpWidget(MaterialApp(theme: style(false), home: CashScreen(
      repo: repo, onSave: (change) async { await shop.commit(change); return true; },
    )));
    final counted = find.widgetWithText(TextField, 'Efectivo contado');
    await tester.ensureVisible(counted);
    await tester.enterText(counted, '25');
    await tester.pumpAndSettle(); // El botón se activa al redibujar.
    final close = find.widgetWithText(FilledButton, 'Cerrar caja');
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirmar cierre'));
    await tester.pumpAndSettle();
    expect(repo.history(), hasLength(1));
    expect(repo.history().single['remainingCash'], 2500);
    expect(repo.history().single['closingWithdrawal'], 0);
    expect(shop.session('Caja principal'), isNull);
    expect(find.widgetWithText(FilledButton, 'Abrir caja'), findsOneWidget);
    expect(find.text('Historial de cajas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cuadre adaptable en escritorio y tema oscuro', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    final repo = CashRepository(shop);
    repo.open('Caja principal', 2500, {'Yape': 1000}, '');
    await tester.pumpWidget(MaterialApp(theme: style(true), home: CashScreen(
      repo: repo, onSave: (change) async { await shop.commit(change); return true; },
    )));
    expect(find.text('Arqueo de efectivo'), findsOneWidget);
    expect(find.text('Saldos digitales'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
