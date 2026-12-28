// Copia del negocio en la cuenta: guardar, buscar y recuperar.
// La base local manda siempre; sin Internet la app sigue y se reintenta después.
import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart' show GZipDecoder, GZipEncoder;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// Archivos privados de cada cuenta, en Supabase Storage: `usuario/huella`.
const _photoBucket = 'fotos';
const _photoBatch = 6;
const cloudCopyEvery = Duration(minutes: 15);

/// El cliente aceptó la copia y hay cambios que todavía no están en su cuenta.
bool cloudCopyPending(Data data) => data['cloudCopy'] == true &&
    (data['revision'] as int? ?? 0) > (data['cloudCopyRevision'] as int? ?? 0);

/// Toca guardar: hay cambios y pasó el intervalo desde la última copia.
bool cloudCopyDue(Data data, DateTime now, {Duration every = cloudCopyEvery}) {
  if (!cloudCopyPending(data)) return false;
  final last = DateTime.tryParse('${data['cloudCopyAt'] ?? ''}');
  return last == null || now.difference(last) >= every || now.isBefore(last);
}

/// Bytes de una foto guardada como texto, o nulo si no se recupera idéntica.
Uint8List? _photoBytes(String value) {
  try {
    final bytes = base64Decode(value);
    return base64Encode(bytes) == value ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// Separa las fotos de los datos. Cada foto se identifica por su contenido:
/// se sube una sola vez y las copias siguientes pesan muy poco.
({Data data, Map<String, Uint8List> photos}) packCloudCopy(Data source) {
  final photos = <String, Uint8List>{};
  dynamic pack(dynamic value) {
    if (value is String && value.length > 4000) {
      final bytes = _photoBytes(value);
      if (bytes == null) return value; // Un texto largo, no una foto.
      final key = sha256.convert(bytes).toString();
      photos[key] = bytes;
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

/// Comprime lo que se sube: un año de ventas pesa unas seis veces menos. El
/// nombre y el equipo quedan a la vista para reconocer la copia sin bajarla.
Data zipCloudCopy(Data data) => {
  'company': {'name': (data['company'] as Map?)?['name']},
  'cloudDevice': data['cloudDevice'],
  'gzip': base64Encode(GZipEncoder().encodeBytes(utf8.encode(jsonEncode(data)))),
};

/// Abre una copia comprimida. Las anteriores, sin comprimir, pasan igual.
dynamic unzipCloudCopy(dynamic payload) => switch (payload) {
  {'gzip': String text} =>
    jsonDecode(utf8.decode(GZipDecoder().decodeBytes(base64Decode(text)))),
  _ => payload,
};

({Data payload, Map<String, Uint8List> photos}) _prepare(Data source) {
  final pack = packCloudCopy(source);
  return (payload: zipCloudCopy(pack.data), photos: pack.photos);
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
    final files = await cloud!.storage.from(_photoBucket).list(path: cloudUser!.id,
      searchOptions: SearchOptions(limit: 1000, offset: keys.length));
    keys.addAll([for (final file in files) file.name]);
    if (files.length < 1000) return keys;
  }
}

/// Una foto que ya no exista no impide recuperar el resto del negocio. Una
/// falla de Internet sí detiene todo, para no dejar una copia a medias.
Future<void> _downloadPhoto(String key, Map<String, String> photos) async {
  try {
    photos[key] = base64Encode(await cloud!.storage.from(_photoBucket)
        .download('${cloudUser!.id}/$key'));
  } on StorageException catch (e) {
    if (e.statusCode != '404' && !e.message.toLowerCase().contains('not found')) rethrow;
  }
}

Future<void> _uploadPhoto(String key, Uint8List bytes) async {
  try {
    await cloud!.storage.from(_photoBucket).uploadBinary('${cloudUser!.id}/$key', bytes,
      fileOptions: const FileOptions(contentType: 'image/jpeg'));
  } on StorageException catch (e) {
    // Ya estaba subida: el nombre es la huella de su contenido.
    if (e.statusCode != '409' && !e.message.toLowerCase().contains('exists')) rethrow;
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
  final payload = await compute(unzipCloudCopy, row['payload']);
  final photos = <String, String>{};
  for (final keys in _batches(cloudPhotoKeys(payload).toList())) {
    await Future.wait([
      for (final key in keys) _downloadPhoto(key, photos),
    ]);
  }
  final data = decodeBackup(jsonEncode(unpackCloudCopy(payload, photos)));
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
  final pack = await compute(_prepare, shop.data);
  // Primero las fotos nuevas; así una copia nunca apunta a una que falte.
  final stored = await _storedPhotos();
  final missing = [for (final key in pack.photos.keys) if (!stored.contains(key)) key];
  for (final keys in _batches(missing)) {
    await Future.wait([for (final key in keys) _uploadPhoto(key, pack.photos[key]!)]);
  }
  final expected = remote?.version ?? 0;
  final saved = await cloud!.rpc('save_pos_backup',
    params: {'p_expected': expected, 'p_payload': pack.payload});
  if (saved != true) throw CloudCopyConflict();
  final unused = [for (final key in stored) if (!pack.photos.containsKey(key)) key];
  if (unused.isNotEmpty) {
    await cloud!.storage.from(_photoBucket)
        .remove([for (final key in unused) '${cloudUser!.id}/$key']);
  }
  await shop.commit(() {
    final data = shop.data, current = data['revision'] as int;
    data['cloudCopyVersion'] = expected + 1;
    data['cloudCopyAt'] = DateTime.now().toIso8601String();
    // Este mismo guardado suma una revisión; no cuenta como cambio pendiente.
    data['cloudCopyRevision'] = current == revision ? current + 1 : revision;
  });
}

Future<void> _removePhotos() async {
  final folder = cloudUser!.id;
  final photos = (await _storedPhotos()).toList();
  for (var i = 0; i < photos.length; i += 100) {
    await cloud!.storage.from(_photoBucket).remove([
      for (final key in photos.sublist(i, min(i + 100, photos.length))) '$folder/$key',
    ]);
  }
}

/// Qué pasó al eliminar la cuenta, en palabras de quien usa la app.
String accountDeletionIssue(Object error, String support) {
  final text = '$error';
  if (RegExp('SocketException|ClientException|Failed host lookup|TimeoutException|RetryableFetch').hasMatch(text)) {
    return 'No hay conexión. Revisa tu Internet e inténtalo de nuevo.';
  }
  final code = switch (error) {
    PostgrestException e => e.code ?? 'datos',
    StorageException e => 'fotos ${e.statusCode ?? ''}'.trim(),
    _ => 'app',
  };
  if (code == 'PGRST301' || code == 'PGRST303' || text.contains('Not signed in')) {
    return 'Tu sesión venció. Cierra sesión, vuelve a entrar e inténtalo de nuevo.';
  }
  return 'No se pudo eliminar y tu negocio sigue intacto. '
      'Escríbenos a $support con este código: $code.';
}

/// Elimina la cuenta, su copia y sus fotos, y luego los datos de este equipo.
/// Si algo falla antes de borrar la cuenta, el negocio sigue intacto aquí.
Future<void> deleteCloudAccount(Shop shop) async {
  final copied = shop.data['cloudCopy'] == true;
  if (copied) await shop.commit(() => shop.data['cloudCopy'] = false);
  try {
    // Una copia automática que ya estaba en camino puede subir una foto más:
    // el servidor lo avisa y se vuelve a intentar.
    for (var turn = 1; ; turn++) {
      await _removePhotos();
      try {
        // Falso: la cuenta ya no existe, por un intento anterior sin respuesta.
        await cloud!.rpc('delete_my_account');
        break;
      } on PostgrestException catch (e) {
        if (turn == 3 || !e.message.contains('Photos pending')) rethrow;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
  } catch (_) {
    // La copia vuelve a quedar activa y pendiente: repone las fotos quitadas.
    if (copied) {
      await shop.commit(() {
        shop.data['cloudCopy'] = true;
        shop.data['cloudCopyRevision'] = 0;
      });
    }
    rethrow;
  }
  await shop.eraseLocal();
}

String cloudCopyDate(DateTime date) {
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
}
