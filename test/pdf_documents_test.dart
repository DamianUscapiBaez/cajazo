import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGP8z4AATAxEcQAz0QEHOoQ+uAAAAABJRU5ErkJggg==';
  for (final image in [png, 'data:image/png;base64,$png', 'invalid']) {
    test('Catálogo con imagen ${image.length}', () async {
      final bytes = await document({'name': 'Mi negocio', 'image': image, 'catalogLayout': 'Tarjetas'}, [
        {'name': 'Café', 'price': '5', 'image': image},
      ]);
      expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    });
  }
  for (final paper in ['58 mm', '80 mm', 'A4']) {
    test('Ticket $paper con logo data URI', () async {
      final bytes = await document({'name': 'Mi negocio', 'image': 'data:image/png;base64,$png'}, [], sale: {
        'id': '1', 'lines': [{'qty': 1, 'name': 'Café', 'amount': 500}],
        'total': 500, 'payments': {'Efectivo': 500},
      }, printer: {'paper': paper});
      expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    });
  }
  test('Tickets en 58 mm, 80 mm y A4 con venta mixta y detalle largo', () async {
    final sale = <String, dynamic>{
      'id': 1, 'at': '2026-12-21 10:36',
      'box': 'Caja principal', 'seller': 'Administrador',
      'customer': 'María Quispe',
      'lines': [
        {'qty': 1, 'name': 'Crema facial hidratante', 'unit': 'Unidad', 'amount': 3450},
        {'qty': 0.333, 'name': 'Manzana verde', 'unit': 'Kg', 'amount': 167},
      ],
      'subtotal': 3617, 'discount': 117, 'total': 3500,
      'payments': {'Efectivo': 2000, 'Yape': 1500},
      'received': 5000, 'change': 3000,
      'note': 'Entrega inmediata',
    };
    final company = {'name': 'Mi negocio', 'ruc': '12345678901',
      'ticketFooter': '¡Gracias por tu compra!', 'phone': '999999999'};
    final before = jsonEncode(sale);
    for (final paper in ['58 mm', '80 mm', 'A4']) {
      final pdf = await document(company, [], sale: sale, printer: {'paper': paper});
      expect(ascii.decode(pdf.take(4).toList()), '%PDF');
      expect(jsonEncode(sale), before, reason: 'El ticket no modifica los datos de venta');
    }
    final longer = <String, dynamic>{...sale,
      'lines': [
        for (int i = 0; i < 80; i++)
          {'qty': 1, 'name': 'Artículo con descripción extensa número $i', 'amount': 100},
      ],
      'total': 8000, 'subtotal': 8000, 'discount': 0,
      'payments': {'Efectivo': 8000}, 'received': 8000, 'change': 0,
    };
    final pdf = await document(company, [], sale: longer, printer: {'paper': '58 mm'});
    expect(ascii.decode(pdf.take(4).toList()), '%PDF');
  });

  test('Cuadre de caja PDF con saldo opcional sin revisar', () async {
    final pdf = await cashReportPdf({
      'box': 'Caja principal', 'start': '2026-12-20 09:00', 'end': '2026-12-20 10:00',
      'opening': 2500, 'cash': 2500, 'count': 2500, 'difference': 0,
      'salesCount': 1, 'total': 500, 'income': 500, 'credit': 0,
      'paymentTotals': {'Yape': 500}, 'expectedMethods': {'Yape': 500},
      'methodKinds': {'Yape': 'Digital'}, 'remainingCash': 2500, 'closingWithdrawal': 0,
    });
    expect(ascii.decode(pdf.take(4).toList()), '%PDF');
  });

  test('Catálogo con colores HEX y tres presentaciones', () async {
    for (final layout in ['Tarjetas', 'Lista', 'Compacto']) {
      final bytes = await document({
        'name': 'Negocio', 'catalogLayout': layout,
        'catalogPrimary': '#14264B', 'catalogAccent': '#2563EB',
      }, [
        {'name': 'Café', 'price': '5', 'unit': 'Unidad', 'category': 'Alimentos'},
        {'name': 'Té', 'price': '4', 'unit': 'Unidad', 'category': 'Alimentos'},
      ]);
      expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    }
  });
  test('Reporte de ventas PDF y rótulo con datos de paquete', () async {
    final report = await salesReportPdf({'name': 'Mi negocio'}, [
      {'id': 1, 'at': '2026-12-20 10:00', 'customer': 'Público general',
       'total': 500, 'payments': {'Efectivo': 500},
       'lines': [{'name':'Pan', 'qty': 1, 'cost': 200}]},
    ], 'Hoy');
    expect(ascii.decode(report.take(4).toList()), '%PDF');
    for (final format in shippingLabelFormats) for (final perPage in ['1', '2', '3', '4']) {
      final label = await shippingLabelPdf({
        'format': format, 'perPage': perPage, 'labelWidth': '70', 'dni': '12345678', 'showDni': 'Sí',
        'note': 'Llamar antes de entregar. ' * 12, 'at': '2026-12-21 10:00', 'id': 'ENV-1', 'sender': 'Negocio', 'recipient': 'Cliente',
        'phone': '999999999', 'city':'Cusco', 'delivery': 'Agencia',
        'agency': 'Transporte', 'freight': 'Pagado', 'packages': '2',
        'weight': '1.5', 'contents': 'Vasos', 'fragile': 'Sí', 'showContact': 'Sí',
      });
      expect(ascii.decode(label.take(4).toList()), '%PDF');
    }
  });
}
