// PIN del dueño. Vive en este equipo, fuera del negocio: no viaja en las copias
// ni en la nube. Se guarda solo su huella, nunca el número.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sembast/sembast.dart';

class OwnerPin extends ChangeNotifier {
  static final instance = OwnerPin();
  static const length = 4, codeLength = 8;

  /// Tras una entrada correcta no se vuelve a pedir durante este tiempo, salvo
  /// que se salga de la aplicación.
  static const session = Duration(minutes: 3);

  /// Cuánto puede estar en segundo plano sin bloquearse al volver.
  static const away = Duration(seconds: 30);
  static const _rounds = 20000, _free = 5;

  final DateTime Function() _clock;
  OwnerPin({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  Database? _db;
  Map<String, Object?>? _data;
  DateTime? _until, _left;
  bool _locked = false, _excused = false;
  int _picking = 0;

  /// Se está viendo una pantalla del dueño; quien entró ya tenía permiso.
  bool inside = false;

  bool get isSet => _data != null;

  /// También se pide al abrir la aplicación.
  bool get atOpen => _data?['atOpen'] == true;

  /// La pantalla completa está bloqueada.
  bool get locked => _locked;

  /// Hay que pedir el PIN antes de una acción del dueño.
  bool get needed => isSet && !(_until?.isAfter(_clock()) ?? false);

  RecordRef<String, Map<String, Object?>> get _record =>
      stringMapStoreFactory.store('pos_device').record('ownerPin');

  Future<void> load(Database db) async {
    _db = db;
    final saved = await _record.get(db);
    _data = saved == null ? null : {...saved};
    _locked = atOpen;
    notifyListeners();
  }

  Future<void> _save() async {
    final db = _db, data = _data;
    if (db == null) return;
    data == null ? await _record.delete(db) : await _record.put(db, data);
  }

  /// PBKDF2 con SHA-256: cada intento cuesta, también a quien copie el archivo.
  static String hash(String secret, String salt) {
    final mac = Hmac(sha256, utf8.encode(secret));
    var block = mac.convert([...base64Decode(salt), 0, 0, 0, 1]).bytes;
    final out = [...block];
    for (var i = 1; i < _rounds; i++) {
      block = mac.convert(block).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= block[j];
      }
    }
    return base64Encode(out);
  }

  static bool _same(String a, String b) {
    var diff = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Los primeros que probaría cualquiera.
  static bool isWeak(String pin) =>
      pin.split('').toSet().length == 1 || '01234567890'.contains(pin) || '9876543210'.contains(pin);

  /// Guarda el PIN y devuelve el código para recuperarlo. Se muestra una vez.
  Future<String> create(String pin) async {
    final random = Random.secure();
    final salt = base64Encode([for (var i = 0; i < 16; i++) random.nextInt(256)]);
    final code = [for (var i = 0; i < codeLength; i++) random.nextInt(10)].join();
    _data = {'salt': salt, 'pin': hash(pin, salt), 'code': hash(code, salt),
      'atOpen': atOpen, 'fails': 0, 'wait': 0};
    _open();
    await _save();
    notifyListeners();
    return code;
  }

  Future<void> remove() async {
    _data = null;
    _until = null;
    _locked = false;
    await _save();
    notifyListeners();
  }

  Future<void> askAtOpen(bool value) async {
    if (_data == null) return;
    _data!['atOpen'] = value;
    await _save();
    notifyListeners();
  }

  /// Nulo si es correcto; si no, qué decir. Desde el quinto error hay que
  /// esperar, y cada vez más, aunque se cierre la aplicación.
  Future<String?> verify(String pin) => _try(pin, 'pin', 'Ese no es el PIN.');

  /// Con el código de recuperación el PIN se borra y se puede crear otro.
  Future<String?> recover(String code) async {
    final problem = await _try(code, 'code', 'Ese no es el código.');
    if (problem == null) await remove();
    return problem;
  }

  Future<String?> _try(String secret, String field, String wrong) async {
    final data = _data;
    if (data == null) return null;
    final now = _clock().millisecondsSinceEpoch, wait = (data['wait'] as int? ?? 0) - now;
    if (wait > 0) return 'Demasiados intentos. Espera ${_text(wait)}.';
    if (_same(hash(secret, data['salt'] as String), data[field] as String)) {
      data..['fails'] = 0..['wait'] = 0;
      _open();
      await _save();
      notifyListeners();
      return null;
    }
    final fails = (data['fails'] as int? ?? 0) + 1;
    final pause = fails < _free ? 0 : 30000 * pow(2, min(fails - _free, 7)).toInt();
    data..['fails'] = fails..['wait'] = pause == 0 ? 0 : now + pause;
    await _save();
    return pause == 0 ? wrong : '$wrong Espera ${_text(pause)}.';
  }

  static String _text(int ms) {
    final seconds = (ms / 1000).ceil();
    return seconds < 90 ? '$seconds segundos' : '${(seconds / 60).ceil()} minutos';
  }

  void _open() {
    _until = _clock().add(session);
    _locked = false;
  }

  /// La aplicación pasó a segundo plano.
  void leave() {
    _excused = _picking > 0;
    if (!_excused) _until = null;
    _left = _clock();
  }

  /// Elegir o guardar un archivo abre una pantalla de Android, pero no es salir
  /// de la aplicación: si se vuelve pronto, todo sigue donde estaba.
  Future<T> picking<T>(Future<T> Function() task) async {
    _picking++;
    try {
      return await task();
    } finally {
      _picking--;
    }
  }

  void comeBack() {
    final left = _left;
    _left = null;
    // Se decidió al salir: Android entrega el archivo antes de avisar que volvió.
    if (_excused) {
      _excused = false;
      if (left != null && _clock().difference(left) < session) {
        if (inside) _until = _clock().add(session);
        return;
      }
      _until = null;
    }
    if (!atOpen || _locked || left == null || _clock().difference(left) < away) return;
    _locked = true;
    notifyListeners();
  }
}
