import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/services/sync/app_update.dart';

void main() {
  test('Avisa solo si la versión publicada es más nueva y tiene enlace seguro', () {
    final row = {'compilacion': 70, 'version': '1.40.0', 'novedades': 'Más rápida',
      'enlace': 'https://ejemplo.com/cajazo.apk'};
    expect(parseUpdate(row, installed: 69)?.version, '1.40.0');
    expect(parseUpdate(row, installed: 70), isNull);
    expect(parseUpdate(null), isNull);
    expect(parseUpdate({...row, 'enlace': ''}, installed: 69), isNull);
    expect(parseUpdate({...row, 'enlace': 'http://ejemplo.com'}, installed: 69), isNull);
    // En Google Play manda la tienda, aunque la fila tenga otro enlace.
    expect(parseUpdate(row, installed: 69, play: true)?.link.host, 'play.google.com');
  });
}
