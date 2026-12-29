import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/services/sync/app_update.dart';
import 'package:runia/runia.dart';

void main() {
  RuniaRelease? release(String version, {String url = 'https://runia.test/app.apk'}) => RuniaRelease.parse(
    {'version': version, 'platform': 'android', 'url': url, 'notes': ' Más rápida '});

  test('Avisa solo si la versión publicada es más nueva', () {
    final list = [release('1.46.0')!];
    expect(newerRelease(list, 'android', installed: '1.45.2')?.version, '1.46.0');
    expect(newerRelease(list, 'android', installed: '1.45.2')?.notes, 'Más rápida');
    expect(newerRelease(list, 'android', installed: '1.46.0'), isNull);
    expect(newerRelease(list, 'windows', installed: '1.45.2'), isNull);
    expect(newerRelease(null, 'android'), isNull);
  });

  test('Compara números y exige un enlace seguro', () {
    expect(release('1.10.0')!.isNewerThan('1.9.9'), isTrue);
    expect(release('1.45')!.isNewerThan('1.45.0'), isFalse);
    expect(release('1.46.0', url: 'http://runia.test/app.apk'), isNull);
  });
}
