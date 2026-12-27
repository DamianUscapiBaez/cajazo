import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';

void main() {
  test('La copia automática respeta permiso, cambios e intervalo', () {
    final now = DateTime(2026, 12, 27, 12);
    final data = initialData()..['revision'] = 5;
    expect(cloudCopyDue(data, now), false);
    data['cloudCopy'] = true;
    expect(cloudCopyDue(data, now), true);
    data['cloudCopyAt'] = now.subtract(const Duration(minutes: 30)).toIso8601String();
    expect(cloudCopyDue(data, now), false);
    data['cloudCopyAt'] = now.subtract(const Duration(hours: 3)).toIso8601String();
    expect(cloudCopyDue(data, now), true);
    data['cloudCopyRevision'] = 5;
    expect(cloudCopyDue(data, now), false);
  });

  test('Las fotos van aparte, sin repetirse, y vuelven a su lugar', () {
    final data = initialData()..['products'] = [
      for (var i = 0; i < 3; i++) {'name': 'P$i', 'image': (i == 2 ? 'b' : 'a') * 50000},
    ];
    final pack = packCloudCopy(data);
    expect(pack.photos.length, 2);
    expect(cloudPhotoKeys(pack.data), pack.photos.keys.toSet());
    expect('${pack.data}'.length < 10000, true);
    expect(unpackCloudCopy(pack.data, pack.photos), data);
  });
}
