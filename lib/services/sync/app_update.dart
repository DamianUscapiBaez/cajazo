// Aviso de versión nueva. Lee la fila `app_version` de Supabase; sin Internet o
// sin configurar no dice nada. En la web no hace falta: se actualiza sola.
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

const _store = 'https://play.google.com/store/apps/details?id=com.runia.cajazo';

class AppUpdate {
  final int build;
  final String version, notes;
  final Uri link;
  const AppUpdate(this.build, this.version, this.notes, this.link);
}

/// La versión publicada, solo si es más nueva que [installed] y tiene enlace.
AppUpdate? parseUpdate(Map<String, dynamic>? row, {int installed = appBuild, bool play = playRelease}) {
  final build = row?['compilacion'];
  if (row == null || build is! int || build <= installed) return null;
  // Lo instalado desde Google Play solo puede actualizarse desde ahí.
  final link = Uri.tryParse(play ? _store : '${row['enlace'] ?? ''}'.trim());
  if (link == null || link.scheme != 'https' || link.host.isEmpty) return null;
  return AppUpdate(build, '${row['version'] ?? ''}'.trim(), '${row['novedades'] ?? ''}'.trim(), link);
}

Future<AppUpdate?> findUpdate() async {
  if (kIsWeb || cloud == null) return null;
  try {
    return parseUpdate(await cloud!.from('app_version').select()
        .eq('id', 1).maybeSingle().timeout(const Duration(seconds: 15)));
  } catch (_) {
    return null;
  }
}

Future<bool> openUpdate(AppUpdate update) async {
  try {
    return await launchUrl(update.link, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
