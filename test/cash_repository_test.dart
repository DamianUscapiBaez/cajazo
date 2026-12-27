import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/cash/repositories/cash_repository.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Recuperar la caja principal conserva las cajas antiguas', () {
    final shop = Shop();
    final repo = CashRepository(shop);
    shop.rows('boxes').clear();
    shop.rows('boxes').add({'name': 'Caja antigua', 'status': 'Inactivo'});
    repo.ensureDefaultBox();
    expect(repo.boxes, ['Caja principal']);
    expect(shop.find('boxes', 'Caja antigua'), isNotNull);
    repo.ensureDefaultBox();
    expect(shop.rows('boxes'), hasLength(2));
  });

  test('Una caja activa existente no se reemplaza', () {
    final shop = Shop();
    final repo = CashRepository(shop);
    shop.rows('boxes').clear();
    shop.rows('boxes').add({'name': 'Mi caja', 'status': 'Activo'});
    repo.ensureDefaultBox();
    expect(repo.boxes, ['Mi caja']);
  });

  test('Importes válidos sin confundir vacío, cero o coma decimal', () {
    expect(cashInput(''), isNull);
    expect(cashInput('0'), 0);
    expect(cashInput('12,30'), 1230);
    expect(cashInput('12.345'), isNull);
    expect(cashInput('-1'), isNull);
    expect(cashInput('NaN'), isNull);
  });

  test('Apertura, venta mixta, crédito, abono, movimientos, cierre y persistencia', () async {
    final db = await databaseFactoryMemory.openDatabase('cash-flow');
    final shop = Shop()..db = db;
    final repo = CashRepository(shop);
    const box = 'Caja principal';
    await shop.commit(() {
      shop.rows('customers').add({'name': 'Ana'});
      shop.rows('products').add({'sku':'A','name':'Producto','unit':'Unidad','price':'10','cost':'4','stock':'12'});
      repo.open(box, 2500, {'Yape':5000, 'Plin':100}, 'Inicio');
    });
    final current = shop.session(box)!;
    await shop.commit(() {
      shop.sell({'A':2},box,'Administrador','Público general',{'Efectivo':500,'Yape':1000,'Plin':500});
      final credit = shop.sell({'A':1},box,'Administrador','Ana',{},credit:true);
      shop.collect(credit, box, 'Yape', 200);
      repo.move(box, current, 'Ingreso', 'Efectivo', 300, 'Cambio');
      repo.move(box, current, 'Egreso', 'Efectivo', 200, 'Gasto');
      repo.move(box, current, 'Retiro', 'Efectivo', 500, 'Retiro dueño');
    });
    final v = repo.summary(current);
    expect(v['cash'], 2600);
    expect(v['salesCount'], 2);
    expect(v['total'], 3000);
    expect(v['income'], 2200);
    expect(v['credit'], 1000);
    expect(v['cashSales'], 500);
    expect(v['digitalIncome'], 1700);
    expect(v['expenses'], 200);
    expect(v['withdrawals'], 500);
    expect(v['grossProfit'], 1800);
    expect(v['netProfit'], 1600);
    expect(methodAmount(v, 'expectedMethods', 'Yape'), 6200);
    expect(methodAmount(v, 'expectedMethods', 'Plin'), 600);
    await expectLater(shop.commit(() => repo.close(box,current,2600,{},2700,'')), throwsStateError);
    final persistedTurn = shop.session(box)!; // commit rollback replaces map.
    await shop.commit(() => repo.close(box,persistedTurn,2500,{'Yape':6200},1000,'Fin'));
    final next = Shop()..db = db;
    next.data = await next.readData(db);
    final history = CashRepository(next).history();
    expect(next.session(box), isNull);
    expect(history.single['difference'], -100);
    expect(history.single['closingWithdrawal'], 1500);
    expect(history.single['remainingCash'], 1000);
    expect((history.single['countMethods'] as Map).containsKey('Plin'), isFalse);
    expect(CashRepository(next).summary(history.single)['salesCount'], 2);
    expect(CashRepository(next).suggestedOpening(box), 1000);
    await next.commit(() => CashRepository(next).open(box,1000,{},'Segundo turno'));
    final second = next.session(box)!;
    expect(CashRepository(next).summary(second)['salesCount'], 0);
    expect(CashRepository(next).summary(second)['cash'], 1000);
    expect(CashRepository(next).history().length, 1);
    await db.close();
  });

  test('No permite saldos iniciales de tarjeta ni movimientos sin fondos', () {
    final shop = Shop();
    final repo = CashRepository(shop);
    expect(() => repo.open('Caja principal',0,{'Tarjeta':100},''), throwsStateError);
    expect(() => repo.open('Caja principal', 10000000000, {}, ''), throwsStateError);
    repo.open('Caja principal',100,{},'');
    final turn = shop.session('Caja principal')!;
    expect(() => repo.move('Caja principal',turn,'Retiro','Efectivo',101,'Retiro'), throwsStateError);
    expect(shop.rows('registerMoves'), isEmpty);
  });

  test('Corrige fondo sin alterar ventas y anula solo aperturas vacías', () async {
    final shop = Shop();
    final repo = CashRepository(shop);
    const box = 'Caja principal';
    await shop.commit(() => repo.open(box, 15000, {'Yape': 100}, ''));
    final shift = shop.session(box)!;
    await shop.commit(() => repo.correctOpening(box, shift, 12000, {'Yape': 500}, 'Error de conteo'));
    expect(shift['cash'], 12000);
    expect(shift['openingCorrections'], hasLength(1));
    expect(shop.expectedMethod(shift, 'Yape'), 500);
    await shop.commit(() => repo.move(box, shift, 'Egreso', 'Efectivo', 2000, 'Insumos'));
    expect(repo.canCancel(shift), isFalse);
    await shop.commit(() => repo.correctOpening(box, shift, 10000, {'Yape': 500}, 'Corrección'));
    expect(shift['cash'], 8000);
    expect(repo.summary(shift)['expenses'], 2000);
    expect(() => repo.cancelOpening(box, shift, 'Error'), throwsStateError);
    expect(() => repo.move(box, shift, 'Retiro', 'Yape', 1, 'Retiro'), throwsStateError);
    await shop.commit(() => repo.close(box, shift, 8000, {}, 0, ''));
    await shop.commit(() => repo.open(box, 0, {}, ''));
    final empty = shop.session(box)!;
    await shop.commit(() => repo.cancelOpening(box, empty, 'Turno equivocado'));
    expect(shop.session(box), isNull);
    expect(repo.history(), hasLength(1));
    expect(empty['cancelledAt'], isNotNull);
  });
}
