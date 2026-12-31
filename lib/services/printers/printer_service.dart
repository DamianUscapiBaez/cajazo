import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:image/image.dart' as img;

import 'package:pos_pro/data/store.dart';

class PrinterDevice {
  final String name, address;
  final bool paired;
  const PrinterDevice({required this.name, required this.address, required this.paired});
  factory PrinterDevice.fromMap(Map row) => PrinterDevice(
    name: '${row['name'] ?? 'Dispositivo'}', address: '${row['address'] ?? ''}',
    paired: row['paired'] == true,
  );
}

/// Canal específico de Android Classic / SPP. Web y escritorio conservan
/// impresión del sistema. Nunca se finge una conexión Bluetooth.
class PrinterService {
  const PrinterService();
  static const channel = MethodChannel('cajita/printer');
  static bool get supportsBluetooth => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool usesBluetooth(Data printer) => supportsBluetooth &&
    printer['link'] == 'Bluetooth' && printer['paper'] != 'A4' &&
    '${printer['bluetoothAddress'] ?? ''}'.isNotEmpty;

  Future<List<PrinterDevice>> paired() async {
    if (!supportsBluetooth) return [];
    final result = await channel.invokeListMethod<dynamic>('devices') ?? [];
    return result.whereType<Map>().map(PrinterDevice.fromMap).where((d) => d.address.isNotEmpty).toList();
  }
  Future<List<PrinterDevice>> scan() async {
    if (!supportsBluetooth) return [];
    final result = await channel.invokeListMethod<dynamic>('scan').timeout(const Duration(seconds: 45)) ?? [];
    return result.whereType<Map>().map(PrinterDevice.fromMap).where((d) => d.address.isNotEmpty).toList();
  }

  Future<String?> connectedAddress() async {
    if (!supportsBluetooth) return null;
    return channel.invokeMethod<String>('status');
  }
  Future<void> openBluetoothSettings() async {
    if (!supportsBluetooth) return;
    await channel.invokeMethod<void>('settings');
  }
  Future<void> connect(String address) async {
    if (!supportsBluetooth) throw UnsupportedError('Bluetooth directo no disponible.');
    await channel.invokeMethod<void>('connect', {'address': address}).timeout(const Duration(seconds: 45));
  }
  Future<void> disconnect() async {
    if (supportsBluetooth) await channel.invokeMethod<void>('disconnect');
  }
  Future<void> write(String address, Uint8List bytes) async {
    if (!supportsBluetooth) throw UnsupportedError('Bluetooth directo no disponible.');
    await channel.invokeMethod<void>('write', {'address': address, 'bytes': bytes}).timeout(const Duration(seconds: 45));
  }
}

int printerCopies(Data config) => number(config['copies'] ?? 1).round().clamp(1, 5).toInt();

/// Texto ESC/POS compatible con impresoras Classic frecuentes. No depende
/// de fuentes ni tamaño de PDF. Logo opcional en formato raster ESC/POS.
class ThermalTicket {
  final Data config;
  const ThermalTicket(this.config);
  int get columns => config['paper'] == '58 mm' ? 32 : 48;
  String safe(Object? value) {
    var text = '${value ?? ''}';
    const from = 'áéíóúüñÁÉÍÓÚÜÑ';
    const to = 'aeiouunAEIOUUN';
    for (var i = 0; i < from.length; i++) {
      text = text.replaceAll(from[i], to[i]);
    }
    return text.replaceAll(RegExp(r'[^\x20-\x7e\n]'), ' ').trim();
  }
  List<String> wrap(Object? value) {
    final result = <String>[];
    for (final part in safe(value).split('\n')) {
      if (part.isEmpty) { result.add(''); continue; }
      for (var i = 0; i < part.length; i += columns) {
        result.add(part.substring(i, (i + columns).clamp(0, part.length).toInt()));
      }
    }
    return result;
  }
  String pair(String label, String amount) {
    final l = safe(label), a = safe(amount);
    if (l.length + a.length + 1 > columns) return '$l\n$a';
    return l + List.filled(columns - l.length - a.length, ' ').join() + a;
  }
  List<int> logoBytes(Object? value) {
    if (config['showLogo'] == false || value is! String || value.trim().isEmpty) return [];
    try {
      final raw = value.trim();
      final decoded = img.decodeImage(raw.startsWith('data:') ? UriData.parse(raw).contentAsBytes() : base64Decode(raw));
      if (decoded == null) return [];
      final scale = (192 / decoded.width).clamp(0.0, 1.0);
      final heightScale = (160 / decoded.height).clamp(0.0, 1.0);
      final ratio = scale < heightScale ? scale : heightScale;
      final picture = img.copyResize(decoded, width: (decoded.width * ratio).round().clamp(1, 192).toInt(), height: (decoded.height * ratio).round().clamp(1, 160).toInt());
      final stride = (picture.width + 7) ~/ 8;
      final raster = Uint8List(stride * picture.height);
      for (var y = 0; y < picture.height; y++) {
        for (var x = 0; x < picture.width; x++) {
          final p = picture.getPixel(x, y);
          final light = (p.rNormalized * .299 + p.gNormalized * .587 + p.bNormalized * .114) * p.aNormalized + (1 - p.aNormalized);
          if (light < .5) raster[y * stride + x ~/ 8] |= 128 >> (x % 8);
        }
      }
      return [27, 97, 1, 29, 118, 48, 0, stride & 255, stride >> 8, picture.height & 255, picture.height >> 8, ...raster, 10, 27, 97, 0];
    } catch (_) { return []; }
  }
  Uint8List encode(Data sale) {
    final company = sale['company'] is Map ? Map<String, dynamic>.from(sale['company'] as Map) : <String, dynamic>{};
    final body = <String>[
      ...wrap(company['name'] ?? 'Mi negocio'),
      if ('${company['ruc'] ?? ''}'.isNotEmpty) ...wrap('RUC: ${company['ruc']}'),
      if ('${company['address'] ?? ''}'.isNotEmpty) ...wrap(company['address']),
      if ('${company['phone'] ?? ''}'.isNotEmpty) ...wrap('Tel: ${company['phone']}'),
      List.filled(columns, '-').join(),
      ...wrap('Ticket interno #${sale['id']}'), ...wrap(sale['at']),
      ...wrap('Cliente: ${sale['customer'] ?? 'Publico general'}'),
      List.filled(columns, '-').join(),
      for (final line in sale['lines'] as List? ?? const []) ...[
        ...wrap(line['name']),
        ...wrap(pair('${qty(number(line['qty']))} ${line['unit'] ?? ''}', money(number(line['amount'])))),
      ],
      List.filled(columns, '-').join(),
      if (sale['subtotal'] != null) ...wrap(pair('Subtotal', money(number(sale['subtotal'])))),
      if (number(sale['discount']) > 0) ...wrap(pair('Descuento', money(number(sale['discount'])))),
      ...wrap(pair('TOTAL', money(number(sale['total'])))),
      for (final entry in (sale['payments'] as Map? ?? {}).entries) ...wrap(pair('${entry.key}', money(number(entry.value)))),
      if (sale['received'] != null) ...wrap(pair('Recibido', money(number(sale['received'])))),
      if (sale['change'] != null) ...wrap(pair('Vuelto', money(number(sale['change'])))),
      if (number(sale['balance']) > 0) ...wrap(pair('Saldo pendiente', money(number(sale['balance'])))),
      if ('${sale['note'] ?? ''}'.isNotEmpty) ...wrap(sale['note']),
      if (config['showFooter'] != false) ...wrap(company['ticketFooter'] ?? company['footer'] ?? config['footer'] ?? 'Gracias por tu compra'),
      'Sin valor fiscal', '', '', '',
    ];
    final logo = logoBytes(company['image']);
    return Uint8List.fromList([
      for (var i = 0; i < printerCopies(config); i++) ...[
        27, 64, ...logo, ...body.join('\n').codeUnits, 10,
        if (config['cut'] == true) ...[29, 86, 0],
      ],
    ]);
  }
}
