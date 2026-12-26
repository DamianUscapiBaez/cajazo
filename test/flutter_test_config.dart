import 'dart:async';

import 'package:pos_pro/app/app_layout.dart';

/// Las pruebas corren como Android; por defecto se revisa el formato web y cada
/// prueba de tablet activa `AppLayout.touchApp`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AppLayout.touchApp = false;
  await testMain();
}
