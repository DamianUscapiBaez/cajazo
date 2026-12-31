// GUÍA DE MANTENIMIENTO: Implementación del servicio photo queue. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajita | Cola persistente de fotografías; coordina ejecución, pausa y reintentos.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sembast/sembast.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_run.dart';

/// Jobs have their own store: sale commits never rewrite photo task payloads.
class PhotoQueue extends ChangeNotifier {
  final Shop shop;
  final jobsStore = stringMapStoreFactory.store('photo_jobs_v1');
  final List<Data> jobs = [];
  final String _lease = uid();
  bool allowed = true,
      paused = false,
      loaded = false,
      _closed = false,
      _pumping = false;
  PhotoExecution? _running;
  Timer? _timer;
  PhotoQueue(this.shop);
  int get waiting => jobs
      .where((j) => ['pending', 'running', 'ready'].contains(j['status']))
      .length;
  Future<void> load() async {
    final db = shop.db;
    if (db != null) {
      final all = await jobsStore.find(
        db,
        finder: Finder(filter: Filter.equals('workspace', shop.workspace)),
      );
      jobs
        ..clear()
        ..addAll(all.map((r) => Map<String, dynamic>.from(r.value)));
      jobs.sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    }
    loaded = true;
    _changed();
    _schedule();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  void _schedule() {
    _timer?.cancel();
    if (_closed || !allowed || paused || !loaded || _pumping) return;
    if (!jobs.any((j) => j['status'] == 'pending' || j['status'] == 'running'))
      return;
    _timer = Timer(const Duration(seconds: 1), () => unawaited(_pump()));
  }

  void setAllowed(bool value) {
    if (allowed == value) return;
    allowed = value;
    if (!value) {
      _timer?.cancel();
      _running?.cancel();
    }
    _changed();
    _schedule();
  }

  /// Controla la pausa de la cola para priorizar las operaciones comerciales.
  void setPaused(bool value) {
    paused = value;
    if (value) {
      _timer?.cancel();
      _running?.cancel();
    }
    _changed();
    _schedule();
  }

  /// Persiste un nuevo trabajo fotográfico para ejecutarlo cuando la cola esté disponible.
  Future<void> enqueue(
    String sku,
    String name,
    String source,
    PhotoSpec spec,
  ) async {
    if (!loaded) await load();
    if (source.isEmpty || source.length > 5500000)
      throw StateError('Selecciona una foto de menos de 4 MB.');
    final id = uid();
    final job = <String, dynamic>{
      'id': id,
      'workspace': shop.workspace,
      'sku': sku,
      'name': name,
      'source': source,
      'spec': spec,
      'status': 'pending',
      'updated': DateTime.now().millisecondsSinceEpoch,
    };
    final db = shop.db;
    if (db != null) {
      await db.transaction((tx) async {
        final list = await jobsStore.find(
          tx,
          finder: Finder(filter: Filter.equals('workspace', shop.workspace)),
        );
        if (list.length >= 12)
          throw StateError('Hay 12 tareas. Elimina tareas antiguas primero.');
        await jobsStore.record(id).put(tx, job);
      });
    } else if (jobs.length >= 12) {
      throw StateError('Hay 12 tareas. Elimina tareas antiguas primero.');
    }
    jobs.add(job);
    _changed();
    _schedule();
  }

  bool _claimable(Data j) =>
      j['status'] == 'pending' ||
      j['status'] == 'running' &&
          DateTime.now().millisecondsSinceEpoch - (j['updated'] as int) >
              600000;

  /// Reserva un trabajo elegible antes de iniciar su procesamiento.
  Future<Data?> _claim() async {
    final db = shop.db;
    Data? found;
    if (db != null) {
      found = await db.transaction((tx) async {
        final all = await jobsStore.find(
          tx,
          finder: Finder(filter: Filter.equals('workspace', shop.workspace)),
        );
        final list = all.map((r) => Map<String, dynamic>.from(r.value)).toList()
          ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
        // Never start a second job if another tab holds a live lease.
        if (list.any((j) => j['status'] == 'running' && !_claimable(j)))
          return null;
        final job = list.where(_claimable).firstOrNull;
        if (job == null) return null;
        job.addAll({
          'status': 'running',
          'lease': _lease,
          'updated': DateTime.now().millisecondsSinceEpoch,
        });
        await jobsStore.record(job['id'] as String).put(tx, job);
        return job;
      });
    } else {
      found = jobs.where(_claimable).firstOrNull;
      found?.addAll({
        'status': 'running',
        'lease': _lease,
        'updated': DateTime.now().millisecondsSinceEpoch,
      });
    }
    if (found != null) _replace(found);
    return found;
  }

  void _replace(Data j) {
    final i = jobs.indexWhere((p) => p['id'] == j['id']);
    if (i < 0) {
      jobs.add(j);
    } else {
      jobs[i] = j;
    }
    _changed();
  }

  /// Actualiza el estado persistido del trabajo y notifica a la interfaz.
  Future<void> _finish(Data job, Data changes) async {
    final db = shop.db;
    final next = <String, dynamic>{
      ...job,
      ...changes,
      'updated': DateTime.now().millisecondsSinceEpoch,
    };
    next.remove('lease');
    bool changed = true;
    if (db != null) {
      changed = await db.transaction((tx) async {
        final old = await jobsStore.record(job['id'] as String).get(tx);
        if (old == null || old['lease'] != _lease) return false;
        await jobsStore.record(job['id'] as String).put(tx, next);
        return true;
      });
    }
    if (changed) _replace(next);
  }

  /// Coordina la ejecución de la cola respetando las restricciones de actividad.
  Future<void> _pump() async {
    if (_closed || !allowed || paused || _pumping) return;
    _pumping = true;
    try {
      final job = await _claim();
      if (job == null) {
        if (shop.db != null) await load();
        return;
      }
      if (_closed || !allowed || paused) {
        /// Actualiza el estado persistido del trabajo y notifica a la interfaz.
        await _finish(job, {'status': 'pending'});
        return;
      }
      try {
        _running = launchPhoto({
          ...Map<String, dynamic>.from(job['spec'] as Map),
          'source': job['source'],
        });
        final result = await _running!.result.timeout(
          const Duration(seconds: 240),
        );

        /// Actualiza el estado persistido del trabajo y notifica a la interfaz.
        await _finish(job, {'status': 'ready', 'output': result, 'error': ''});
      } on PhotoCancelled {
        /// Actualiza el estado persistido del trabajo y notifica a la interfaz.
        await _finish(job, {'status': 'pending'});
      } catch (e) {
        _running?.cancel();

        /// Actualiza el estado persistido del trabajo y notifica a la interfaz.
        await _finish(job, {'status': 'error', 'error': e.toString()});
      } finally {
        _running = null;
      }
    } catch (e) {
      // Do not discard a persistent job on storage errors. Its lease expires.
      paused = true;
      _changed();
    } finally {
      _pumping = false;
      _schedule();
    }
  }

  Future<void> retry(Data job) async {
    if (job['status'] != 'error') return;
    final next = <String, dynamic>{...job, 'status': 'pending', 'error': ''};
    final db = shop.db;
    if (db != null) {
      final ok = await db.transaction((tx) async {
        final old = await jobsStore.record(job['id'] as String).get(tx);
        if (old?['status'] != 'error') return false;
        await jobsStore.record(job['id'] as String).put(tx, next);
        return true;
      });
      if (!ok) {
        await load();
        return;
      }
    }
    _replace(next);
    _schedule();
  }

  Future<void> remove(Data job) async {
    if (job['status'] == 'running') return;
    final db = shop.db;
    if (db != null) {
      final ok = await db.transaction((tx) async {
        final old = await jobsStore.record(job['id'] as String).get(tx);
        if (old?['status'] == 'running') return false;
        await jobsStore.record(job['id'] as String).delete(tx);
        return true;
      });
      if (!ok) {
        await load();
        return;
      }
    }
    jobs.removeWhere((j) => j['id'] == job['id']);
    _changed();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _running?.cancel();
    super.dispose();
  }
}
