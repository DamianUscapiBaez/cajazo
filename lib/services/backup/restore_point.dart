// Lo que había antes de restaurar, para poder volver. Queda solo en este
// equipo, fuera del negocio, y se borra a los siete días.
import 'dart:convert';

import 'package:archive/archive.dart' show GZipDecoder, GZipEncoder;
import 'package:flutter/foundation.dart' show compute;
import 'package:sembast/sembast.dart';

import 'package:pos_pro/data/store.dart';

const restorePointDays = 7;

RecordRef<String, Map<String, Object?>> _record(Shop shop) =>
    stringMapStoreFactory.store('pos_device').record(restorePointKey(shop.workspace));

String _pack(Data data) => base64Encode(GZipEncoder().encodeBytes(utf8.encode(jsonEncode(data))));
Data _unpack(String text) =>
    jsonDecode(utf8.decode(GZipDecoder().decodeBytes(base64Decode(text)))) as Data;

/// Se llama antes de reemplazar los datos. Un negocio vacío no se guarda.
Future<void> keepRestorePoint(Shop shop) async {
  final db = shop.db;
  if (db == null || shop.isPractice || shop.rows('products').isEmpty && shop.rows('sales').isEmpty) return;
  await _record(shop).put(db, {'at': DateTime.now().toIso8601String(), 'gzip': await compute(_pack, shop.data)});
}

/// Cuándo se guardó, o nulo. Borra el que ya venció.
Future<DateTime?> restorePointDate(Shop shop) async {
  final db = shop.db;
  if (db == null || shop.isPractice) return null;
  final at = DateTime.tryParse('${(await _record(shop).get(db))?['at'] ?? ''}');
  if (at == null) return null;
  if (DateTime.now().difference(at).inDays < restorePointDays) return at;
  await _record(shop).delete(db);
  return null;
}

Future<Data?> readRestorePoint(Shop shop) async {
  final row = shop.db == null ? null : await _record(shop).get(shop.db!);
  return row == null ? null : compute(_unpack, row['gzip'] as String);
}

Future<void> dropRestorePoint(Shop shop) async {
  if (shop.db != null) await _record(shop).delete(shop.db!);
}
