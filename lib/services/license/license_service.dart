// Licencia de Cajazo en Runia: prueba gratis, clave y vencimiento. Si no se
// compila con RUNIA_URL y RUNIA_PUBLIC_KEY queda apagada y nada se limita.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:runia/runia.dart';
import 'package:sembast/sembast.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

const _url = String.fromEnvironment('RUNIA_URL');
const _publicKey = String.fromEnvironment('RUNIA_PUBLIC_KEY');

/// Número con código de país, sin signos: 51987654321.
const supportWhatsapp = String.fromEnvironment('RUNIA_WHATSAPP');
const licensingEnabled = _url != '' && _publicKey != '';

/// Ventas que se permiten mientras no se pudo conectar ni una vez.
const graceSales = 20;

int salesSince(Shop shop, String since) =>
    shop.rows('sales').where((v) => '${v['at']}'.compareTo(since) >= 0).length;

/// Datos del equipo, fuera del negocio: no viajan en las copias de seguridad.
class _DeviceStore implements RuniaStore {
  final Database db;
  _DeviceStore(this.db);
  RecordRef<String, Map<String, Object?>> _record(String key) =>
      stringMapStoreFactory.store('pos_device').record(key);

  Future<String?> get(String key) async => (await _record(key).get(db))?['value'] as String?;
  Future<void> put(String key, String value) => _record(key).put(db, {'value': value});

  @override
  Future<String?> read() => get('runia');
  @override
  Future<void> write(String value) => put('runia', value);
}

class LicenseService extends ChangeNotifier {
  /// Una sola por equipo, aunque se cambie de cuenta.
  static final instance = LicenseService();
  static const _channel = MethodChannel('cajazo/device');

  Runia? _runia;
  String _since = '';
  Future<void>? _starting;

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

  RuniaLicense get license => _runia?.license ?? RuniaLicense.none(DateTime.now());

  /// Runia ya conoce a este equipo o negocio y pide la clave.
  bool get _needsKey => const {'needs_key', 'seats', 'installation', 'suspended'}.contains(problem?.code);

  /// Solo las ventas nuevas dependen de la licencia. Ver y exportar, nunca.
  bool canSell(Shop shop) {
    if (!licensingEnabled) return true;
    final runia = _runia;
    if (runia == null) return true; // Todavía abriendo: no se frena a nadie.
    unawaited(runia.touch());
    if (license.status == RuniaStatus.none) {
      return !_needsKey && salesSince(shop, _since) < graceSales;
    }
    return license.canOperate;
  }

  /// Abre lo guardado y, si hace falta, empieza la prueba o consulta. No falla:
  /// sin Internet se vuelve a intentar al regresar a la app.
  Future<void> start(Shop shop, Future<bool> Function(void Function()) save) =>
      _starting ??= _start(shop, save).whenComplete(() => _starting = null);

  Future<void> _start(Shop shop, Future<bool> Function(void Function()) save) async {
    if (!licensingEnabled || shop.db == null) return;
    try {
      final runia = _runia ??= await _open(shop.db!);
      if (license.status == RuniaStatus.none) {
        if (_needsKey) return;
        final business = await _business(shop, save);
        await runia.startTrial(name: '${shop.data['company']?['name'] ?? 'Mi negocio'}',
          email: cloudUser?.email, business: business);
      } else if (runia.shouldRefresh) {
        await runia.refresh();
      }
      problem = null;
    } on RuniaException catch (e) {
      problem = e;
    } catch (e) {
      debugPrint('Licencia: $e');
    }
    notifyListeners();
  }

  Future<Runia> _open(Database db) async {
    final store = _DeviceStore(db);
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
    _since = await store.get('since') ?? '';
    if (_since.isEmpty) await store.put('since', _since = stamp());
    final runia = Runia(RuniaConfig(server: Uri.parse(_url), product: 'cajazo',
      publicKey: _publicKey, device: device, label: label), store);
    await runia.load();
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
      await runia.activate(key, email: cloudUser?.email, business: business is String ? business : null);
      problem = null;
      notifyListeners();
      return null;
    } on RuniaException catch (e) {
      return e.message;
    }
  }

  /// Pregunta ahora, por ejemplo después de renovar.
  Future<String?> refresh() async {
    try {
      await _runia?.refresh();
      problem = null;
      notifyListeners();
      return null;
    } on RuniaException catch (e) {
      if (!e.isOffline) problem = e;
      notifyListeners();
      return e.message;
    }
  }
}
