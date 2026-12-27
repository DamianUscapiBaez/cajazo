// Copia del negocio en la cuenta: guardar, buscar y recuperar.
// La base local manda siempre; sin Internet la app sigue y se reintenta después.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

/// Copia encontrada en la cuenta.
class CloudCopy {
  final int version;
  final DateTime updatedAt;
  final String business, device;
  const CloudCopy(this.version, this.updatedAt, this.business, this.device);
}

/// Otro equipo guardó una copia después. Nunca se reemplaza sola.
class CloudCopyConflict implements Exception {
  @override
  String toString() => 'Otro equipo guardó una copia más reciente en tu cuenta. '
      'Revísala en Ajustes antes de reemplazarla.';
}

const _photoBatch = 20;
const _copyEvery = Duration(hours: 2);

/// Toca guardar: el cliente lo aceptó, hay cambios y pasó el intervalo.
bool cloudCopyDue(Data data, DateTime now) {
  if (data['cloudCopy'] != true) return false;
  if ((data['revision'] as int? ?? 0) <= (data['cloudCopyRevision'] as int? ?? 0)) return false;
  final last = DateTime.tryParse('${data['cloudCopyAt'] ?? ''}');
  return last == null || now.difference(last) >= _copyEvery || now.isBefore(last);
}

/// Separa las fotos de los datos. Cada foto se identifica por su contenido:
/// se sube una sola vez y las copias siguientes pesan muy poco.
({Data data, Map<String, String> photos}) packCloudCopy(Data source) {
  final photos = <String, String>{};
  dynamic pack(dynamic value) {
    if (value is String && value.length > 4000) {
      final key = sha256.convert(utf8.encode(value)).toString();
      photos[key] = value;
      return <String, dynamic>{'_cloudPhoto': key};
    }
    if (value is List) return [for (final item in value) pack(item)];
    if (value is Map) {
      return <String, dynamic>{for (final e in value.entries) '${e.key}': pack(e.value)};
    }
    return value;
  }
  final data = pack(source) as Data;
  return (data: data, photos: photos);
}

/// Claves de las fotos que necesita una copia.
Set<String> cloudPhotoKeys(dynamic value) => switch (value) {
  {'_cloudPhoto': String key} => {key},
  Map map => {for (final item in map.values) ...cloudPhotoKeys(item)},
  List list => {for (final item in list) ...cloudPhotoKeys(item)},
  _ => <String>{},
};

/// Devuelve las fotos a su lugar.
dynamic unpackCloudCopy(dynamic value, Map<String, String> photos) => switch (value) {
  {'_cloudPhoto': String key} => photos[key] ?? '',
  Map map => <String, dynamic>{
    for (final e in map.entries) '${e.key}': unpackCloudCopy(e.value, photos)},
  List list => [for (final item in list) unpackCloudCopy(item, photos)],
  _ => value,
};

Iterable<List<T>> _batches<T>(List<T> items) sync* {
  for (var i = 0; i < items.length; i += _photoBatch) {
    yield items.sublist(i, min(i + _photoBatch, items.length));
  }
}

Future<Set<String>> _storedPhotos() async {
  final keys = <String>{};
  while (true) {
    final rows = await cloud!.from('pos_photos').select('key')
        .eq('owner', cloudUser!.id).order('key').range(keys.length, keys.length + 999);
    keys.addAll([for (final row in rows) '${row['key']}']);
    if (rows.length < 1000) return keys;
  }
}

Future<CloudCopy?> findCloudCopy() async {
  final row = await cloud!.from('pos_backups')
      .select('version,updated_at,business:payload->company->>name,device:payload->>cloudDevice')
      .eq('owner', cloudUser!.id).maybeSingle();
  if (row == null) return null;
  return CloudCopy(row['version'] as int,
    DateTime.parse('${row['updated_at']}').toLocal(),
    '${row['business'] ?? ''}', '${row['device'] ?? ''}');
}

/// Descarga la copia lista para guardar en este equipo.
Future<Data> readCloudCopy(int revision) async {
  final row = await cloud!.from('pos_backups')
      .select('version,payload').eq('owner', cloudUser!.id).single();
  final photos = <String, String>{};
  for (final keys in _batches(cloudPhotoKeys(row['payload']).toList())) {
    final rows = await cloud!.from('pos_photos').select('key,data')
        .eq('owner', cloudUser!.id).inFilter('key', keys);
    for (final photo in rows) { photos['${photo['key']}'] = '${photo['data']}'; }
  }
  final data = decodeBackup(jsonEncode(unpackCloudCopy(row['payload'], photos)));
  data['revision'] = revision;
  data['realtimeEnabled'] = false;
  data['businessReady'] = true;
  data['cloudCopy'] = true;
  data['cloudCopyVersion'] = row['version'];
  data['cloudCopyRevision'] = revision + 1;
  data['cloudCopyAt'] = DateTime.now().toIso8601String();
  data['cloudDevice'] = _newDevice();
  return data;
}

String _newDevice() {
  final random = Random.secure();
  return [for (var i = 0; i < 16; i++) random.nextInt(16).toRadixString(16)].join();
}

/// Guarda la copia. [replace] solo tras confirmarlo con la persona.
Future<void> saveCloudCopy(Shop shop, {bool replace = false}) async {
  if (shop.data['cloudDevice'] is! String) {
    await shop.commit(() => shop.data['cloudDevice'] = _newDevice());
  }
  final remote = await findCloudCopy();
  final mine = remote == null || remote.device == shop.data['cloudDevice'] ||
      remote.version == shop.data['cloudCopyVersion'];
  if (!mine && !replace) throw CloudCopyConflict();
  final revision = shop.data['revision'] as int;
  final pack = await compute(packCloudCopy, shop.data);
  // Primero las fotos nuevas; así una copia nunca apunta a una que falte.
  final stored = await _storedPhotos();
  final missing = [for (final key in pack.photos.keys) if (!stored.contains(key)) key];
  for (final keys in _batches(missing)) {
    await cloud!.from('pos_photos').upsert(
      [for (final key in keys) {'key': key, 'data': pack.photos[key]}],
      onConflict: 'owner,key', ignoreDuplicates: true);
  }
  final expected = remote?.version ?? 0;
  final saved = await cloud!.rpc('save_pos_backup',
    params: {'p_expected': expected, 'p_payload': pack.data});
  if (saved != true) throw CloudCopyConflict();
  final unused = [for (final key in stored) if (!pack.photos.containsKey(key)) key];
  for (final keys in _batches(unused)) {
    await cloud!.from('pos_photos').delete().eq('owner', cloudUser!.id).inFilter('key', keys);
  }
  await shop.commit(() {
    final data = shop.data, current = data['revision'] as int;
    data['cloudCopyVersion'] = expected + 1;
    data['cloudCopyAt'] = DateTime.now().toIso8601String();
    // Este mismo guardado suma una revisión; no cuenta como cambio pendiente.
    data['cloudCopyRevision'] = current == revision ? current + 1 : revision;
  });
}

String cloudCopyDate(DateTime date) {
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
}
