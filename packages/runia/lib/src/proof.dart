import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

final _ed25519 = Ed25519();

String toUrl(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
List<int> fromUrl(String text) => base64Url.decode(base64Url.normalize(
    text.replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '')));
String sha256Hex(String text) => hash.sha256.convert(utf8.encode(text)).toString();

String newUuid() {
  final random = Random.secure();
  final b = List<int>.generate(16, (_) => random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Identidad de esta instalación. La semilla privada nunca sale del equipo.
class Identity {
  final String clientId, publicKey;
  final SimpleKeyPair _pair;
  final List<int> seed;
  Identity._(this.clientId, this.publicKey, this._pair, this.seed);

  static Future<Identity> create() {
    final random = Random.secure();
    return open(newUuid(), List<int>.generate(32, (_) => random.nextInt(256)));
  }

  static Future<Identity> open(String clientId, List<int> seed) async {
    final pair = await _ed25519.newKeyPairFromSeed(seed);
    return Identity._(clientId, toUrl((await pair.extractPublicKey()).bytes), pair, seed);
  }

  Future<String> sign(String message) async =>
      toUrl((await _ed25519.sign(utf8.encode(message), keyPair: _pair)).bytes);
}

/// Comprueba la firma de Runia y que el permiso sea de esta app, instalación y
/// equipo. Devuelve sus datos o nulo.
Future<Map<String, dynamic>?> verifyLease(String lease, {required List<String> trustedKeys,
    required String product, required Identity identity, required String device}) async {
  try {
    final parts = lease.split('.');
    if (parts.length != 3 || lease.length > 16384) return null;
    final header = jsonDecode(utf8.decode(fromUrl(parts[0])));
    if (header is! Map || header['alg'] != 'EdDSA') return null;
    var trusted = false;
    for (final key in trustedKeys) {
      trusted = trusted || await _ed25519.verify(utf8.encode('${parts[0]}.${parts[1]}'),
        signature: Signature(fromUrl(parts[2]),
          publicKey: SimplePublicKey(fromUrl(key), type: KeyPairType.ed25519)));
    }
    if (!trusted) return null;
    final claims = jsonDecode(utf8.decode(fromUrl(parts[1]))) as Map<String, dynamic>;
    final mine = claims['iss'] == 'runia-control' && claims['purpose'] == 'app' &&
        claims['aud'] == product && claims['client_id'] == identity.clientId &&
        claims['installation_public_key'] == identity.publicKey && claims['device'] == device &&
        claims['iat'] is int && claims['exp'] is int;
    return mine ? claims : null;
  } catch (_) {
    return null;
  }
}
