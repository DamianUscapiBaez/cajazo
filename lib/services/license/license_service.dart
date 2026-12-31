// Licencia de Cajita en Runia: prueba gratis, clave y vencimiento. Si no se
// compila con RUNIA_URL y RUNIA_PUBLIC_KEY queda apagada y nada se limita.
import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:runia/runia.dart';
import 'package:sembast/sembast.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

const _url = String.fromEnvironment('RUNIA_URL');
const _publicKey = String.fromEnvironment('RUNIA_PUBLIC_KEY');

/// Número con código de país, sin signos: 51987654321.
const supportWhatsapp = String.fromEnvironment('RUNIA_WHATSAPP',
    defaultValue: '51942833044');
const licensingEnabled = _url != '' && _publicKey != '';

/// La prueba empieza en el equipo, aunque no haya Internet. Runia la registra
/// después y descuenta los días que ya pasaron.
const trialDays = 15;

/// Modo gratis del invitado cuando termina su prueba. No vence.
const freeSales = 5, freeProducts = 10;

/// Las anuladas también cuentan: anular no devuelve el cupo del día.
int salesOn(Shop shop, String day) =>
    shop.rows('sales').where((v) => '${v['at']}'.startsWith(day)).length;
int activeProducts(Shop shop) => shop.rows('products').where((p) => p['archived'] != true).length;

/// Datos del equipo, fuera del negocio: no viajan en las copias de seguridad.
class _DeviceStore implements RuniaStore {
  final Database db;
  _DeviceStore(this.db);
  RecordRef<String, Map<String, Object?>> _record(String key) =>
      stringMapStoreFactory.store('pos_device').record(key);

  Future<String?> get(String key) async => (await _record(key).get(db))?['value'] as String?;
  Future<void> put(String key, String value) => _record(key).put(db, {'value': value});

  @override
  Future<String?> read() => get('runia_cajita');
  @override
  Future<void> write(String value) => put('runia_cajita', value);
}

class LicenseService extends ChangeNotifier {
  /// Una sola por equipo. Con cuenta, Runia busca el plan por el correo.
  static final instance = LicenseService();
  static const _channel = MethodChannel('cajita/device');

  Runia? _runia;
  Future<void>? _starting;
  String _consulted = ''; // Día y cuenta de la última respuesta de Runia.

  /// Último rechazo de Runia, para explicarlo.
  RuniaException? problem;

  /// Planes en venta según el panel de Runia. Nulo: todavía no se pudieron leer.
  List<RuniaPlan>? plans;

  /// El plan contratado, si sigue en venta.
  RuniaPlan? get currentPlan => license.trial ? null
      : plans?.where((p) => p.code == license.plan).firstOrNull;

  Future<void> loadPlans() async {
    try {
      plans = await _runia?.plans() ?? plans;
      notifyListeners();
    } on RuniaException catch (e) {
      debugPrint('Planes: $e');
    }
  }

  /// Versiones publicadas en Runia, una vez al día. Nulo: ya se preguntó hoy,
  /// no hay Internet o esta compilación no usa Runia.
  Future<List<RuniaRelease>?> releasesOnceADay() async {
    final runia = _runia, store = _store;
    if (runia == null || store == null || await store.get('releases') == date()) return null;
    try {
      final list = await runia.releases();
      await store.put('releases', date());
      return list;
    } on RuniaException catch (e) {
      debugPrint('Versiones: $e');
      return null;
    }
  }

  Future<Runia>? _opening;
  _DeviceStore? _store;
  int _from = 0, _seen = 0; // Inicio de la prueba y última hora vista, en ms.

  /// Hora que no retrocede: atrasar el reloj no alarga la prueba.
  int get _now => max(DateTime.now().millisecondsSinceEpoch, _seen);

  /// Runia ya registró a este equipo.
  bool get registered => _runia != null && _runia!.license.status != RuniaStatus.none;

  RuniaLicense get license {
    if (registered) return _runia!.license;
    final now = DateTime.fromMillisecondsSinceEpoch(_now);
    return _from == 0 || needsKey ? RuniaLicense.none(now) : localTrial(_from, now);
  }

  /// Prueba que lleva el propio equipo mientras no se conecta.
  static RuniaLicense localTrial(int from, DateTime now) {
    final ends = from ~/ 1000 + trialDays * Duration.secondsPerDay;
    return RuniaLicense.fromClaims({'status': 'active', 'trial': true, 'max_installations': 0,
      'license_expires_at': ends, 'exp': ends}, now);
  }

  /// Runia ya conoce a este equipo o negocio y pide la clave.
  bool get needsKey => const {'needs_key', 'seats', 'installation', 'suspended', 'expired', 'changes'}
      .contains(problem?.code);

  /// Correo de la cuenta abierta, o nulo si es invitado.
  String? get account => cloudUser?.email;

  /// El plan de este equipo sigue a la cuenta abierta.
  bool get linked => account != null && _linked == account && license.status == RuniaStatus.active;
  String _linked = '';

  // Espera un pago hasta esta hora: mientras, se pregunta al volver a la app.
  int _waiting = 0, _asked = 0;

  /// La persona pidió su plan: el panel puede activarlo en cualquier momento.
  Future<void> expectPlan() async {
    _waiting = _now + Duration.millisecondsPerDay;
    await _store?.put('waiting', '$_waiting');
  }

  /// Permiso de la sesión abierta, o nulo si no hay cuenta o no se pudo renovar.
  Future<String?> _session() async {
    final auth = cloud?.auth;
    var session = auth?.currentSession;
    if (auth == null || session == null) return null;
    if (session.isExpired) {
      try {
        session = (await auth.refreshSession()).session;
      } catch (e) {
        debugPrint('Sesión: $e');
        return null;
      }
    }
    return session?.accessToken;
  }

  /// Verdadero si la cuenta tiene un plan y ya quedó en este equipo. Falso si no
  /// tiene, o si no se puede saber ahora: se sigue como sin cuenta.
  Future<bool> _claim(Runia runia, Shop shop, {String? replace, bool asked = false}) async {
    final email = account, session = await _session();
    if (email == null || session == null) return false;
    final business = shop.data['businessId'];
    try {
      await runia.account(session, business: business is String && business.length == 36 ? business : null,
        replace: replace, asked: asked);
    } on RuniaException catch (e) {
      if (const {'no_plan', 'accounts', 'session', 'unverified', 'server'}.contains(e.code)) {
        debugPrint('Cuenta: ${e.code}');
        _accountNote = e.code == 'no_plan' ? null : e.message;
        return false;
      }
      // Lo que diga la cuenta no quita la prueba que este equipo ya tiene.
      if (runia.license.canOperate && !asked) return false;
      rethrow;
    }
    _accountNote = null;
    await _remember(runia.linked ? email : '');
    return true;
  }
  String? _accountNote;

  Future<void> _remember(String email) async {
    _linked = email;
    _waiting = 0;
    await _store?.put('linked', email);
    await _store?.put('waiting', '0');
  }

  /// Sin prueba ni plan, o con la licencia desactivada: sigue usando Cajita,
  /// con topes. Vale igual para invitados y cuentas.
  bool isFree(Shop shop) => !shop.isPractice && !license.canOperate;

  /// Solo registrar cosas nuevas depende de la licencia. Ver, nunca.
  bool canSell(Shop shop) {
    if (!licensingEnabled || shop.isPractice || _runia == null) return true; // Abriendo: no se frena a nadie.
    unawaited(_touch());
    return license.canOperate || isFree(shop) && salesOn(shop, date()) < freeSales;
  }

  bool canAddProduct(Shop shop) => !licensingEnabled || _runia == null ||
      !isFree(shop) || activeProducts(shop) < freeProducts;

  /// La importación trae muchos de golpe: es parte del plan.
  bool canImport(Shop shop) => !licensingEnabled || _runia == null || !isFree(shop);

  /// En modo gratis cada archivo se exporta, y cada copia se restaura, una vez
  /// al día: los datos son del comerciante y siempre puede llevárselos.
  Future<bool> canToday(Shop shop, String action) async =>
      !licensingEnabled || _runia == null || !isFree(shop) ||
      !usedOn(await _store?.get('free:$action'), _today);

  Future<void> markToday(String action) async => _store?.put('free:$action', _today);

  String get _today => DateTime.fromMillisecondsSinceEpoch(_now).toIso8601String().substring(0, 10);

  /// Atrasar el reloj del equipo no devuelve el uso del día.
  static bool usedOn(String? last, String today) => last != null && last.compareTo(today) >= 0;

  Future<void> _touch() async {
    await _runia?.touch();
    if (_now - _seen < 3600 * 1000) return;
    _seen = _now;
    await _store?.put('seen', '$_seen');
  }

  /// Lee la licencia del equipo o empieza su prueba. No usa Internet.
  Future<void> open(Shop shop) async {
    if (!licensingEnabled || shop.db == null) return;
    try {
      _runia ??= await (_opening ??= _open(shop.db!));
      if (!registered && _from == 0) {
        _from = _seen = _now;
        await _store!.put('trial', '$_from');
        await _store!.put('seen', '$_seen');
      }
    } catch (e) {
      debugPrint('Licencia: $e');
    } finally {
      _opening = null;
    }
  }

  /// Un rechazo de Runia se recuerda: cerrar la app no devuelve la prueba.
  Future<void> _settle(RuniaException? reason) async {
    problem = reason;
    if (reason == null || needsKey) await _store?.put('denied', reason?.message ?? '');
    notifyListeners();
  }

  /// Registra la prueba en Runia o consulta la licencia. No falla: sin Internet
  /// todo sigue igual y se vuelve a intentar al regresar a la app.
  Future<void> start(Shop shop, Future<bool> Function(void Function()) save) =>
      _starting ??= _start(shop, save).whenComplete(() => _starting = null);

  Future<void> _start(Shop shop, Future<bool> Function(void Function()) save) async {
    if (!licensingEnabled || shop.db == null) return;
    await open(shop);
    final runia = _runia;
    if (runia == null) return;
    final today = '${date()} ${shop.workspace}';
    // Quien acaba de pagar no espera a mañana.
    final paying = _now < _waiting && _now - _asked > 45000;
    if (paying) _asked = _now;
    try {
      await _touch();
      if (!registered) {
        // Tras un rechazo se vuelve a preguntar al día siguiente o con otra cuenta.
        if (needsKey && _consulted == today && !paying) return;
        final business = await _business(shop, save);
        if (!await _claim(runia, shop)) await runia.startTrial(name: '${shop.data['company']?['name'] ?? 'Mi negocio'}',
          email: cloudUser?.email, business: business, used: Duration(milliseconds: _now - _from));
      } else {
        // Una vez al día por equipo: Runia puede dormir el resto del tiempo.
        // Sin plan, otra cuenta sí puede traer uno.
        final paid = license.status == RuniaStatus.active;
        if ((paid && (account == null || _linked == account) ? _consulted.startsWith(date()) : _consulted == today) && !(paying && !paid)) return;
        if (!await _claim(runia, shop)) await runia.refresh();
      }
      await _answered(today);
      await _settle(null);
    } on RuniaException catch (e) {
      if (!e.isOffline) await _answered(today);
      await _settle(e);
    } catch (e) {
      debugPrint('Licencia: $e');
    }
  }

  Future<void> _answered(String when) async {
    _consulted = when;
    await _store?.put('consulted', when);
  }

  Future<Runia> _open(Database db) async {
    final store = _store = _DeviceStore(db);
    var device = '', label = '';
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final row = await _channel.invokeMapMethod<String, String>('info') ?? const {};
      device = row['id'] ?? '';
      label = row['name'] ?? '';
    }
    if (device.isEmpty) {
      device = await store.get('device') ?? '';
      if (device.isEmpty) await store.put('device', device = newOperationId());
      label = kIsWeb ? 'Navegador' : 'Equipo';
    }
    final runia = Runia(RuniaConfig(server: Uri.parse(_url), product: 'cajita',
      publicKey: _publicKey, device: device, label: label), store);
    await runia.load();
    _from = int.tryParse(await store.get('trial') ?? '') ?? 0;
    _seen = int.tryParse(await store.get('seen') ?? '') ?? 0;
    _consulted = await store.get('consulted') ?? '';
    _linked = await store.get('linked') ?? '';
    _waiting = int.tryParse(await store.get('waiting') ?? '') ?? 0;
    final denied = await store.get('denied') ?? '';
    if (denied.isNotEmpty) problem = RuniaException('needs_key', denied);
    return runia;
  }

  /// Identifica al negocio y viaja en su copia: restaurar no da otra prueba.
  Future<String> _business(Shop shop, Future<bool> Function(void Function()) save) async {
    final known = shop.data['businessId'];
    if (known is String && known.length == 36) return known;
    final h = newOperationId();
    final id = '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20, 32)}';
    if (!await save(() => shop.data['businessId'] = id)) throw StateError('sin guardar');
    return id;
  }

  /// Nulo si la clave quedó activa; si no, el motivo para mostrar.
  Future<String?> activate(String key, Shop shop) async {
    final runia = _runia;
    if (runia == null) return 'Espera un momento e inténtalo de nuevo.';
    try {
      final business = shop.data['businessId'];
      final email = account;
      await runia.activate(key, email: email, business: business is String ? business : null,
        session: await _session());
      await _remember(runia.linked && email != null ? email : '');
      await _settle(null);
      return null;
    } on RuniaException catch (e) {
      return e.message;
    }
  }

  /// Pone el plan de la cuenta en este equipo, en el lugar de [device].
  Future<String?> replaceDevice(RuniaDevice device, Shop shop) => _askAccount(shop, device.id);

  Future<String?> _askAccount(Shop shop, [String? replace]) async {
    final runia = _runia;
    if (runia == null) return 'Espera un momento e inténtalo de nuevo.';
    try {
      if (!await _claim(runia, shop, replace: replace, asked: true)) {
        return _accountNote ?? (await _session() == null
            ? 'No se pudo comprobar tu cuenta. Revisa tu Internet o vuelve a entrar.'
            : 'Todavía no hay un plan activo en $account.');
      }
      await _settle(null);
      return null;
    } on RuniaException catch (e) {
      // Con prueba vigente se explica, pero no se pierde lo que queda de ella.
      if (e.isOffline) return e.message;
      if (license.canOperate) {
        problem = e;
        notifyListeners();
      } else {
        await _settle(e);
      }
      return e.message;
    }
  }

  /// Pregunta ahora, por ejemplo después de pagar. Nulo si todo salió bien.
  Future<String?> refresh(Shop shop, Future<bool> Function(void Function()) save) async {
    if (account != null && license.status != RuniaStatus.active) {
      final reason = await _askAccount(shop);
      if (reason == null || registered && license.status != RuniaStatus.offline || problem?.devices.isNotEmpty == true || needsKey) return reason;
    }
    if (!registered) {
      problem = null;
      await start(shop, save);
      return problem?.message;
    }
    try {
      await _runia!.refresh();
      await _settle(null);
      return null;
    } on RuniaException catch (e) {
      if (!e.isOffline) await _settle(e);
      return e.message;
    }
  }
}
