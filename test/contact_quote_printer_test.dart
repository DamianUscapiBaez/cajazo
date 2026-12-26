import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/directories/repositories/contact_repository.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/services/documents/quotes/quote_pdf_builder.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/printers/printer_service.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Contactos: alta, edición, histórico, persistencia y eliminación', () async {
    final db = await databaseFactoryMemory.openDatabase('contact-quote-v1');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    final repo = ContactRepository(shop, (action) async {
      await shop.commit(action);
      return true;
    });
    expect(await repo.upsert('customers', {'name': 'Lucía', 'phone': '987654321'}), isTrue);
    expect(await repo.upsert('customers', {'name': ' lucía '}), isFalse);
    final row = repo.rows('customers').single;
    final id = row['_id'];
    await shop.commit(() => shop.rows('quotes').add({'id':'C1', 'customer':'Lucía'}));
    expect(await repo.upsert('customers', {'name': 'Otro'}, old: row), isFalse);
    expect(await repo.upsert('customers', {'name': 'Lucía', 'phone': '900000000'}, old: row), isTrue);
    await expectLater(repo.remove('customers', row), throwsStateError);
    expect(await repo.upsert('suppliers', {'name': 'Proveedor uno'}), isTrue);
    expect(await repo.remove('suppliers', repo.rows('suppliers').single), isTrue);
    final restored = Shop()..db = db;
    restored.data = await restored.readData(db);
    expect(restored.rows('customers').single['_id'], id);
    expect(restored.rows('customers').single['phone'], '900000000');
    expect(restored.rows('quotes').single['customer'], 'Lucía');
    expect(restored.rows('suppliers'), isEmpty);
  });

  test('Plantillas: claves históricas, importes, logo, pie y tres PDF', () async {
    final quote = <String, dynamic>{
      'id': 'C-1', 'at':'2026-12-22', 'valid':'2026-12-31', 'customer':'Lucía',
      'company': {'name':'Mi negocio','ruc':'12345678901','footer':'Gracias'},
      'lines': [{'name':'Café 500 g','qty':2,'unit':'Unidad','unitPrice':500,'amount':1000}],
      'subtotal':1000,'discount':100,'total':900, 'note':'Entrega coordinada',
    };
    final outputs = <String>{};
    for (final template in QuoteTemplate.values) {
      final data = {...quote, 'template':template.key};
      final model = QuotePdfData(data);
      expect(model.template, template);
      expect(model.total, 900);
      expect(model.footer, 'Gracias');
      expect(model.price(model.lines.single), 'S/ 5.00');
      final before = jsonEncode(data);
      final bytes = await quotePdfBytes(data);
      expect(ascii.decode(bytes.take(4).toList()), '%PDF');
      expect(jsonEncode(data), before);
      outputs.add(base64Encode(bytes));
    }
    expect(outputs.length, 3);
    expect(QuoteTemplate.parse('formato antiguo desconocido'), QuoteTemplate.executive);
  });

  test('Impresión: copias, corte optativo y migración aditiva', () {
    final config = <String,dynamic>{'paper':'58 mm', 'copies':2,'cut':true};
    final encoder = ThermalTicket(config);
    final bytes = encoder.encode({'id':1,'company':{'name':'Café'}, 'lines':[],
      'total':500,'payments':{'Efectivo':500}});
    expect(encoder.columns, 32);
    expect(encoder.safe('Café y piña'), 'Cafe y pina');
    expect(bytes.where((b) => b == 27).length, 2);
    expect(bytes.where((b) => b == 29).length, 2);
    final old = initialData()..['printer'] = {'paper':'58 mm','name':'Anterior','footer':'Adiós'};
    final restored = normalizeVariants(old);
    expect(restored['printer']['copies'], 1);
    expect(restored['printer']['paper'], '58 mm');
    expect(restored['printer']['footer'], 'Adiós');
  });
}
