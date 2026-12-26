// GUÍA DE MANTENIMIENTO: Implementación del servicio photo run. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajazo | Contrato común para ejecutar y cancelar tareas fotográficas.
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_run_native.dart'
    if (dart.library.js_interop) 'package:pos_pro/services/photos/photo_run_web.dart'
    as platform;

import 'photo_execution.dart';

export 'photo_execution.dart';

PhotoExecution launchPhoto(PhotoSpec spec) => platform.launch(spec);
