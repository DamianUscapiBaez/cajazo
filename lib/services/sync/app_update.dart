// Aviso de versión nueva. Las versiones se publican en el panel de Runia y se
// preguntan una vez al día. Lo instalado desde Google Play lo actualiza la
// tienda, y la versión web se actualiza sola.
import 'package:flutter/foundation.dart';
import 'package:runia/runia.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

class AppUpdate {
  final String version, notes;
  final Uri link;
  const AppUpdate(this.version, this.notes, this.link);
}

/// La versión publicada para [platform], solo si es más nueva que [installed].
AppUpdate? newerRelease(List<RuniaRelease>? releases, String platform, {String installed = appVersion}) {
  final release = releases?.where((r) => r.platform == platform).firstOrNull;
  if (release == null || !release.isNewerThan(installed)) return null;
  return AppUpdate(release.version, release.notes.trim(), release.url);
}

Future<AppUpdate?> findUpdate() async {
  final platform = switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.windows => 'windows',
    _ => null,
  };
  if (kIsWeb || playRelease || platform == null) return null;
  return newerRelease(await LicenseService.instance.releasesOnceADay(), platform);
}

Future<bool> openUpdate(AppUpdate update) async {
  try {
    return await launchUrl(update.link, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
