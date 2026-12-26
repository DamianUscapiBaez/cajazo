// GUÍA DE MANTENIMIENTO: Implementación del servicio live events. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Servicio de eventos; no depende de pantallas.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sembast/sembast.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

/// Private metadata notifications; not an inventory synchronization protocol.
/// Sales remain authoritative in the local store. No product data or images
/// are sent by this channel. A durable outbox lives alongside the local DB.
class LiveEvents extends ChangeNotifier {
  final Shop shop;
  RealtimeChannel? _channel;
  Timer? _retry;
  bool _closed = false, _sending = false;
  int _failures = 0;
  String status = 'Local';
  final List<Map<String, dynamic>> recent = [];
  LiveEvents(this.shop);
  bool get enabled =>
      shop.data['realtimeEnabled'] == true &&
      cloud != null &&
      cloudUser?.id == shop.workspace;
  void _notify() {
    if (!_closed) notifyListeners();
  }

  void start() {
    if (_closed || !enabled || _channel != null) return;
    final client = cloud!;
    status = 'Conectando';
    _notify();
    _channel = client
        .channel('pos-events-${shop.workspace}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'pos_events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner',
            value: shop.workspace,
          ),
          callback: (payload) {
            if (_closed || !enabled) return;
            final row = payload.newRecord;
            if (row['owner'] != shop.workspace) return;
            if (recent.any((r) => r['event_id'] == row['event_id'])) return;
            recent.insert(0, Map<String, dynamic>.from(row));
            if (recent.length > 20) recent.removeLast();
            _notify();
          },
        )
        .subscribe((state, error) {
          if (_closed || !enabled) return;
          status = state == RealtimeSubscribeStatus.subscribed
              ? 'Conectado'
              : 'Sin conexión';
          _notify();
          if (state == RealtimeSubscribeStatus.subscribed) unawaited(flush());
        });
    unawaited(flush());
  }

  /// Envía los eventos pendientes al canal remoto; conserva los pendientes ante fallos.
  Future<void> flush() async {
    if (_closed || !enabled || _sending || shop.db == null) return;
    _retry?.cancel();
    _sending = true;
    try {
      final client = cloud!;
      final all = await shop.outbox.find(
        shop.db!,
        finder: Finder(
          filter: Filter.equals('workspace', shop.workspace),
          limit: 20,
        ),
      );
      for (final item in all) {
        if (_closed || !enabled) return;
        final row = item.value;
        await client
            .from('pos_events')
            .upsert(
              {
                'owner': shop.workspace,
                'event_id': item.key,
                'kind': row['kind'],
                'created_local': row['at'],
              },
              onConflict: 'owner,event_id',
              ignoreDuplicates: true,
            )
            .timeout(const Duration(seconds: 12));
        await shop.outbox.record(item.key).delete(shop.db!);
      }
      _failures = 0;
      if (all.length == 20)
        _retry = Timer(const Duration(seconds: 1), () => unawaited(flush()));
    } catch (e) {
      _failures = (_failures + 1).clamp(1, 6).toInt();
      if (!_closed && enabled)
        _retry = Timer(
          Duration(seconds: 2 << _failures),
          () => unawaited(flush()),
        );
    } finally {
      _sending = false;
      _notify();
    }
  }

  void stop() {
    _retry?.cancel();
    _retry = null;
    final channel = _channel;
    _channel = null;
    if (channel != null && cloud != null)
      unawaited(cloud!.removeChannel(channel));
    status = 'Local';
    _notify();
  }

  @override
  void dispose() {
    _closed = true;
    stop();
    super.dispose();
  }
}
