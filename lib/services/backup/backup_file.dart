// Copia de seguridad en un archivo `.cajita`: comprimida y cifrada con la
// contraseña del dueño. Un solo byte cambiado y no se abre.
//
// Formato: CAJITA1\n · vueltas (4 bytes) · sal (16) · nonce (12) · datos · sello (16)
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' show GZipDecoder, GZipEncoder;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart' show compute;

const backupExtension = 'cajita';
const minBackupPassword = 8;

/// La contraseña no corresponde, o alguien cambió el archivo.
class WrongBackupPassword implements Exception {
  const WrongBackupPassword();
  @override
  String toString() => 'La contraseña no es correcta o el archivo está dañado.';
}

final _magic = ascii.encode('CAJITA1\n');
const _rounds = 150000, _saltAt = 12, _nonceAt = 28, _dataAt = 40, _seal = 16;

// Mismo cálculo en el celular, en la web y en Windows.
final _cipher = DartChacha20.poly1305Aead();

Future<SecretKey> _key(String password, List<int> salt, int rounds) =>
    DartPbkdf2(macAlgorithm: const DartHmac(DartSha256()), iterations: rounds, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

bool isSealedBackup(Uint8List bytes) {
  if (bytes.length < _dataAt + _seal) return false;
  for (var i = 0; i < _magic.length; i++) {
    if (bytes[i] != _magic[i]) return false;
  }
  return true;
}

/// Fuera del hilo de la pantalla: la contraseña cuesta a propósito.
Future<Uint8List> sealBackup(String json, String password) => compute(_sealWork, (json, password));
Future<String> openBackup(Uint8List bytes, String password) => compute(_openWork, (bytes, password));

Future<Uint8List> _sealWork((String, String) input) async {
  final random = Random.secure();
  List<int> fresh(int n) => [for (var i = 0; i < n; i++) random.nextInt(256)];
  final head = Uint8List(_dataAt)..setAll(0, _magic)..setAll(_saltAt, fresh(16))..setAll(_nonceAt, fresh(12));
  ByteData.sublistView(head).setUint32(8, _rounds);
  final box = await _cipher.encrypt(GZipEncoder().encodeBytes(utf8.encode(input.$1)),
    secretKey: await _key(input.$2, head.sublist(_saltAt, _nonceAt), _rounds),
    nonce: head.sublist(_nonceAt, _dataAt), aad: head);
  return (BytesBuilder(copy: false)..add(head)..add(box.cipherText)..add(box.mac.bytes)).toBytes();
}

Future<String> _openWork((Uint8List, String) input) async {
  final bytes = input.$1;
  if (!isSealedBackup(bytes)) throw const FormatException('Este archivo no es una copia de Cajita');
  final head = Uint8List.sublistView(bytes, 0, _dataAt);
  final rounds = ByteData.sublistView(head).getUint32(8), end = bytes.length - _seal;
  // Un archivo alterado no puede dejar la app calculando sin fin.
  if (rounds < 1000 || rounds > 2000000) throw const WrongBackupPassword();
  try {
    final clear = await _cipher.decrypt(
      SecretBox(Uint8List.sublistView(bytes, _dataAt, end), nonce: head.sublist(_nonceAt, _dataAt),
        mac: Mac(bytes.sublist(end))),
      secretKey: await _key(input.$2, head.sublist(_saltAt, _nonceAt), rounds), aad: head);
    return utf8.decode(GZipDecoder().decodeBytes(clear));
  } on SecretBoxAuthenticationError {
    throw const WrongBackupPassword();
  }
}

/// «Bodega La Esquina» → `Bodega-La-Esquina-2026-12-31`.
String backupName(Object? business, String day) {
  const from = 'áéíóúüñÁÉÍÓÚÜÑ', to = 'aeiouunAEIOUUN';
  final plain = '${business ?? ''}'.split('').map((c) {
    final i = from.indexOf(c);
    return i < 0 ? c : to[i];
  }).join().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return '${plain.isEmpty ? 'Cajita' : plain.substring(0, min(plain.length, 40))}-$day';
}
