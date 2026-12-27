// Pagos de Yape y Plin leídos de los avisos del celular. Llegan de este equipo
// o, por la cuenta, de otro celular con Cajazo. Solo avisan: cobra la persona.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/services/sync/cloud_connection.dart';

const _channel = MethodChannel('cajazo/payments');

class PaymentNotice {
  final String id, app, sender, code;
  final int cents;
  final DateTime at;
  const PaymentNotice({required this.id, required this.app, required this.cents,
    required this.at, this.sender = '', this.code = ''});

  static PaymentNotice? parse(Map row) {
    final at = row['at'] is int ? DateTime.fromMillisecondsSinceEpoch(row['at'] as int)
        : DateTime.tryParse('${row['paid_at']}')?.toLocal();
    final cents = row['cents'];
    if (at == null || cents is! int) return null;
    return PaymentNotice(id: '${row['id']}', app: '${row['app']}', cents: cents, at: at,
      sender: '${row['sender'] ?? ''}', code: '${row['code'] ?? ''}');
  }
}

/// Pagos de [app]: primero los del importe exacto, de todo el día, y luego los
/// de otro importe que acaban de llegar.
List<PaymentNotice> paymentsFor(List<PaymentNotice> all, String app, int due,
    {Set<String> except = const {}}) =>
  all.where((p) => p.app == app && !except.contains(p.id) && (p.cents == due ||
      DateTime.now().difference(p.at) < const Duration(minutes: 15))).toList()
    ..sort((a, b) => (a.cents == due) != (b.cents == due)
        ? (a.cents == due ? -1 : 1) : b.at.compareTo(a.at));

typedef PaymentStatus = ({bool available, bool granted, bool sharing, String unread});

abstract final class PaymentNotices {
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool _remote = true;

  static Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } catch (_) {
      return null;
    }
  }

  static Future<PaymentStatus> status() async {
    // La sesión pudo cerrarse con la app apagada: en local no se envía nada.
    if (cloudUser == null) await stopSharing();
    final row = await _call<Map>('status') ?? const {};
    return (available: row['available'] == true, granted: row['granted'] == true,
      sharing: row['sharing'] == true, unread: '${row['unread'] ?? ''}');
  }

  static Future<void> openSettings() => _call<void>('settings');
  static Future<void> openAppDetails() => _call<void>('details');

  /// La pantalla de cobro ya muestra los pagos: no hace falta otro aviso.
  static bool checkoutOpen = false;

  /// Pagos sin usar de las últimas 24 horas, sin repetir.
  static Future<List<PaymentNotice>> recent() async {
    final since = DateTime.now().subtract(const Duration(hours: 24));
    final found = <String, PaymentNotice>{};
    void add(List rows) {
      for (final row in rows.whereType<Map>()) {
        final p = PaymentNotice.parse(row);
        if (p != null && p.at.isAfter(since)) found[p.id] = p;
      }
    }
    if (cloudUser != null && _remote) {
      try {
        add(await cloud!.from('pos_payments').select().eq('used', false)
            .gte('paid_at', since.toUtc().toIso8601String())
            .order('paid_at', ascending: false).limit(60).timeout(const Duration(seconds: 8)));
      } catch (e) {
        // Falta ejecutar el SQL: no insiste hasta volver a abrir la app.
        if ('$e'.contains('PGRST205') || '$e'.contains('42P01')) _remote = false;
      }
    }
    add(await _call<List>('recent') ?? const []);
    return found.values.toList();
  }

  /// Un pago vale para una sola venta, también en los otros equipos.
  static Future<void> use(List<String> ids) async {
    if (ids.isEmpty) return;
    await _call<void>('use', ids);
    if (cloudUser == null || !_remote) return;
    try {
      await cloud!.rpc('use_payments', params: {'p_ids': ids});
    } catch (_) { /* Deja de salir en un día. */ }
  }

  /// Este celular empieza a mandar sus pagos a la cuenta. La llave solo sirve
  /// para eso y no caduca con la sesión, por eso avisa con la app cerrada.
  static Future<void> share() async {
    if (cloudUser == null) throw StateError('Entra con tu cuenta.');
    final random = Random.secure();
    final token = base64UrlEncode(List.generate(36, (_) => random.nextInt(256)));
    await cloud!.rpc('add_payment_key', params: {'p_key': token});
    await _call<void>('share', {'url': cloudUrl, 'key': cloudKey, 'token': token});
  }

  static Future<void> stopSharing() => _call<void>('stop');
}
