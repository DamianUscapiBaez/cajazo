import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Venta mixta con descuento y servicio persiste sin mover stock del servicio', () async {
    final db = await databaseFactoryMemory.openDatabase('checkout-v2');
    final s = Shop()..db = db;
    await s.commit(() {
      s.rows('products').add({'sku':'A','name':'Uva','price':'10','cost':'4','stock':'5','unit':'Kg'});
      s.rows('sessions').add({'box':'Caja principal','opening':1000,'cash':1000,'total':0,'openingMethods':{'Yape':500}});
    });
    await s.commit(() => s.sell({'A':.5,'V':1},'Caja principal','Administrador','Público general',{'Efectivo':300,'Yape':500},discount:200,received:500,references:{'Yape':' 012345678 ','Plin':'999'},variable:{'V':{'name':'Servicio','price':'5','cost':'1','unit':'Unidad','allowBackorder':'Sí'}}));
    final reopened = Shop()..db=db;
    reopened.data=await reopened.readData(db);
    final sale=reopened.rows('sales').single;
    expect(sale['total'],800);
    expect(sale['discount'],200);
    expect(sale['change'],200);
    // Solo se guarda el código de un método que participó en el cobro.
    expect(sale['paymentRefs'],{'Yape':'012345678'});
    expect(reopened.product('A')!['stock'],'4.5');
    expect(reopened.rows('log').length,1);
    expect(reopened.session('Caja principal')!['cash'],1300);
    expect(reopened.expectedMethod(reopened.session('Caja principal')!,'Yape'),1000);
    await expectLater(reopened.commit(()=>reopened.sell({'A':1},'Caja principal','Administrador','Público general',{'Yape':100},discount:0)),throwsStateError);
    expect(reopened.rows('sales').length,1);
    await db.close();
  });
}
