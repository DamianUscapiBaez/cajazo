/// Una versión publicada en el panel de Runia para descargar.
class RuniaRelease {
  final String version, notes;

  /// `android` o `windows`.
  final String platform;
  final Uri url;
  const RuniaRelease({required this.version, required this.platform, required this.url, this.notes = ''});

  static RuniaRelease? parse(Object? data) {
    if (data case {'version': final String version, 'platform': final String platform, 'url': final String url}) {
      final link = Uri.tryParse(url);
      if (link == null || link.scheme != 'https' || link.host.isEmpty) return null;
      return RuniaRelease(version: version, platform: platform, url: link,
        notes: data['notes'] is String ? data['notes'] as String : '');
    }
    return null;
  }

  /// Compara números, no texto: 1.10 es más nueva que 1.9.
  bool isNewerThan(String installed) {
    List<int> parts(String v) => [for (final n in v.split(RegExp(r'[^0-9]+'))) if (n.isNotEmpty) int.parse(n)];
    final a = parts(version), b = parts(installed);
    for (var i = 0; i < a.length || i < b.length; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
