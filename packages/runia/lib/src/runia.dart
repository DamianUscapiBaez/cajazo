import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'device.dart';
import 'license.dart';
import 'plan.dart';
import 'proof.dart';
import 'release.dart';

class RuniaConfig {
  /// Dirección de Runia Control, sin `/api`.
  final Uri server;
  final String product;

  /// Clave pública que imprime `php artisan runia:keys`. No es secreta.
  final String publicKey;

  /// Claves anteriores, solo mientras dure un cambio de clave de firma.
  final List<String> previousKeys;

  /// Dato propio del equipo que sobrevive a reinstalar. Viaja solo su huella.
  final String device;

  /// Nombre del equipo, para reconocerlo en el panel.
  final String? label;
  const RuniaConfig({required this.server, required this.product, required this.publicKey,
    required this.device, this.label, this.previousKeys = const []});
}

/// Dónde guarda la app el estado: un solo texto. Usa almacenamiento privado.
abstract interface class RuniaStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// [code] es estable: offline, clock, key, expired, suspended, seats, needs_key,
/// installation, product, signature, server. Con cuenta, además: no_plan, session,
/// unverified, accounts, changes. [message] se puede mostrar.
class RuniaException implements Exception {
  final String code, message;

  /// Con `seats`, los equipos que ocupan el plan de la cuenta.
  final List<RuniaDevice> devices;
  const RuniaException(this.code, this.message, [this.devices = const []]);
  bool get isOffline => code == 'offline';
  @override
  String toString() => message;
}

class Runia {
  final RuniaConfig config;
  final RuniaStore store;
  final http.Client _http;
  final DateTime Function() _clock;
  Runia(this.config, this.store, {http.Client? client, DateTime Function()? clock})
      : _http = client ?? http.Client(), _clock = clock ?? DateTime.now;

  late Identity _identity;
  Map<String, dynamic>? _claims;
  String? _lease;
  // Milisegundos: última hora conocida, última consulta y desfase con Runia.
  int _seen = 0, _checked = 0, _shift = 0;
  bool _ready = false;
  Future<void> _queue = Future.value();

  String get _device => sha256Hex('runia-device-v1\u0000${config.product}\u0000${config.device}');

  /// Hora corregida. Atrasar el reloj del equipo no alarga la licencia.
  DateTime get _now {
    final local = _clock().millisecondsSinceEpoch + _shift;
    return DateTime.fromMillisecondsSinceEpoch(local > _seen ? local : _seen);
  }

  /// Situación en este instante. No usa Internet.
  RuniaLicense get license {
    final claims = _claims;
    return claims == null ? RuniaLicense.none(_now) : RuniaLicense.fromClaims(claims, _now);
  }

  /// Conviene consultar: pasó medio día o la licencia no permite trabajar.
  bool get shouldRefresh => _claims != null &&
      (!license.canOperate || (_now.millisecondsSinceEpoch - _checked).abs() > 12 * 3600 * 1000);

  /// Lee lo guardado. Llamar una vez al abrir la app.
  Future<RuniaLicense> load() => _serial(() async {
    await _open();
    await _touch();
    return license;
  });

  /// Empieza la prueba, o vuelve a la que ya tenía este equipo, correo o negocio.
  /// [business] es un UUID que viaja dentro de la copia de seguridad del negocio.
  /// [used]: lo que ya usó sin Internet, para que esos días cuenten.
  Future<RuniaLicense> startTrial({required String name, String? email, String? business,
      Duration used = Duration.zero}) =>
      _serial(() async {
        await _open();
        final who = '${email ?? ''}\n${business ?? ''}\n$name';
        return _apply(await _post('trial', sha256Hex(who),
          {'name': name, 'email': email, 'business': business, 'label': config.label,
            if (used > Duration.zero) 'used_seconds': used.inSeconds}));
      });

  /// La última respuesta unió la licencia a la cuenta que hizo la consulta.
  bool get linked => _linked;
  bool _linked = false;

  /// El plan de la cuenta que inició sesión, sin escribir una clave. [session] es
  /// el token de acceso del servicio de cuentas: Runia lo comprueba y no lo guarda.
  /// [replace]: equipo que deja su lugar a este. [asked]: lo pidió la persona, no
  /// es la consulta del día.
  Future<RuniaLicense> account(String session, {String? business, String? replace, bool asked = false}) =>
      _serial(() async {
        await _open();
        final what = '${business ?? ''}\n${replace ?? ''}\n${asked ? '1' : '0'}\n$session';
        return _apply(await _post('account', sha256Hex(what), {'session': session, 'business': business,
          'replace': replace, 'asked': asked, 'label': config.label}));
      });

  /// Usa una clave comprada. Acepta minúsculas y espacios. Con [session], la
  /// licencia queda unida a esa cuenta.
  Future<RuniaLicense> activate(String key, {String? email, String? business, String? session}) =>
      _serial(() async {
        await _open();
        final typed = key.trim();
        if (typed.isEmpty) throw const RuniaException('key', 'Escribe tu clave.');
        final who = '${email ?? ''}\n${business ?? ''}\n$typed${session == null ? '' : '\n$session'}';
        return _apply(await _post('activate', sha256Hex(who),
          {'key': typed, 'email': email, 'business': business, 'session': session, 'label': config.label}));
      });

  /// Consulta a Runia: recoge renovaciones y alarga el uso sin Internet. Si falla
  /// la conexión, la licencia guardada sigue valiendo.
  Future<RuniaLicense> refresh() => _serial(() async {
    await _open();
    final id = _claims?['installation_id'] as String?;
    if (id == null) return license;
    try {
      return await _apply(await _post('check', id, {'installation_id': id}));
    } on RuniaException catch (e) {
      // Solo una respuesta clara de Runia retira el permiso.
      if (e.code == 'installation') {
        _claims = null;
        _lease = null;
        await _save();
      }
      rethrow;
    }
  });

  /// Planes en venta, del más barato al más caro. No necesita licencia.
  Future<List<RuniaPlan>> plans() async {
    final data = await _send(http.Request('GET', _uri('/api/v1/app/plans', {'product': config.product})));
    if (data.$1 != 200) _reject(data.$1, data.$2);
    final list = data.$2['plans'];
    return [if (list is List) for (final item in list) if (RuniaPlan.parse(item) case final plan?) plan];
  }

  /// Última versión publicada para cada plataforma. No necesita licencia.
  Future<List<RuniaRelease>> releases() async {
    final data = await _send(http.Request('GET', _uri('/api/v1/app/releases', {'product': config.product})));
    if (data.$1 != 200) _reject(data.$1, data.$2);
    final latest = data.$2['latest'];
    return [if (latest is Map) for (final item in latest.values) if (RuniaRelease.parse(item) case final release?) release];
  }

  /// Anota la hora actual. Llamarlo de vez en cuando, por ejemplo al vender.
  Future<void> touch() => _serial(_touch);

  // ---------------------------------------------------------------------------

  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _open() async {
    if (_ready) return;
    Map<String, dynamic>? data;
    final raw = await store.read();
    if (raw != null) {
      try { data = jsonDecode(raw) as Map<String, dynamic>; } catch (_) { data = null; }
    }
    final seed = data?['seed'], client = data?['client'];
    if (data == null || seed is! String || client is! String) {
      _identity = await Identity.create();
      _ready = true;
      await _save();
      return;
    }
    _identity = await Identity.open(client, fromUrl(seed));
    _seen = data['seen'] as int? ?? 0;
    _checked = data['checked'] as int? ?? 0;
    _shift = data['shift'] as int? ?? 0;
    final lease = data['lease'];
    if (lease is String) {
      _claims = await _verify(lease);
      if (_claims != null) _lease = lease;
    }
    _ready = true;
  }

  Future<void> _save() => store.write(jsonEncode({
    'client': _identity.clientId, 'seed': toUrl(_identity.seed), 'lease': _lease,
    'seen': _seen, 'checked': _checked, 'shift': _shift,
  }));

  Future<void> _touch() async {
    if (!_ready) return;
    final now = _now.millisecondsSinceEpoch;
    if (now - _seen < 3600 * 1000) return;
    _seen = now;
    await _save();
  }

  Future<Map<String, dynamic>?> _verify(String lease) => verifyLease(lease,
    trustedKeys: [config.publicKey, ...config.previousKeys],
    product: config.product, identity: _identity, device: _device);

  Future<RuniaLicense> _apply(Map<String, dynamic> reply) async {
    final lease = reply['lease'];
    final claims = lease is String ? await _verify(lease) : null;
    if (claims == null) {
      throw const RuniaException('server', 'La respuesta de Runia no es válida. Actualiza la app.');
    }
    final server = (claims['iat'] as int) * 1000;
    final shift = server - _clock().millisecondsSinceEpoch;
    _shift = shift.abs() > 300 * 1000 ? shift : 0; // Reloj del equipo mal puesto.
    _linked = reply['linked'] == true;
    _claims = claims;
    _lease = lease as String;
    _seen = server;
    _checked = server;
    await _save();
    return license;
  }

  Future<Map<String, dynamic>> _post(String action, String subject, Map<String, Object?> extra) async {
    var shift = _shift;
    for (var attempt = 0; ; attempt++) {
      final path = '/api/v1/app/$action';
      final time = (_clock().millisecondsSinceEpoch + shift) ~/ 1000;
      final message = ['runia-app-v1', 'POST', path, config.product, _identity.clientId,
        _identity.publicKey, _device, subject, '$time'].join('\n');
      final body = <String, Object?>{
        'product': config.product, 'client_id': _identity.clientId, 'public_key': _identity.publicKey,
        'device': _device, 'timestamp': time, 'signature': await _identity.sign(message),
        for (final e in extra.entries) if (e.value != null) e.key: e.value,
      };
      final (status, data) = await _send(http.Request('POST', _uri(path))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body));
      if (status == 200) return data;
      final code = data['code'];
      if (code == 'clock' && attempt == 0 && data['server_time'] is int) {
        shift = (data['server_time'] as int) * 1000 - _clock().millisecondsSinceEpoch;
        continue;
      }
      _reject(status, data);
    }
  }

  Uri _uri(String path, [Map<String, String>? query]) => config.server.replace(
    path: '${config.server.path.replaceFirst(RegExp(r'/$'), '')}$path', queryParameters: query);

  /// El servidor puede estar dormido: mientras despierta responde 502 o 503.
  Future<(int, Map<String, dynamic>)> _send(http.Request request) async {
    for (var turn = 1; ; turn++) {
      final answer = await _once(http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = request.bodyBytes);
      if (turn == 4 || !const {502, 503, 504}.contains(answer.$1)) return answer;
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }

  Future<(int, Map<String, dynamic>)> _once(http.Request request) async {
    request.headers['Accept'] = 'application/json';
    final http.Response response;
    try {
      response = await _http.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const RuniaException('offline', 'No se pudo conectar. Revisa tu Internet.');
    }
    try {
      return (response.statusCode, jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
    } catch (_) {
      return (response.statusCode, const <String, dynamic>{});
    }
  }

  Never _reject(int status, Map<String, dynamic> data) {
    if (data['code'] case final String code) {
      final list = data['devices'];
      throw RuniaException(code, '${data['message']}', [if (list is List)
        for (final item in list) if (RuniaDevice.parse(item) case final device?) device]);
    }
    throw switch (status) {
      422 => const RuniaException('data', 'Revisa los datos y vuelve a intentarlo.'),
      429 => const RuniaException('server', 'Demasiados intentos. Espera un minuto.'),
      _ => const RuniaException('server', 'Runia no está disponible. Inténtalo más tarde.'),
    };
  }
}
