import 'dart:convert';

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
    data['cloudCopyAt'] = now.subtract(const Duration(minutes: 2)).toIso8601String();
    expect(cloudCopyDue(data, now), false);
    data['cloudCopyAt'] = now.subtract(const Duration(minutes: 6)).toIso8601String();
    expect(cloudCopyDue(data, now), true);
    data['cloudCopyRevision'] = 5;
    expect(cloudCopyDue(data, now), false);
  });

  test('Las fotos van aparte, sin repetirse, y vuelven a su lugar', () {
    String photo(int byte) => base64Encode(List.filled(40000, byte));
    final data = initialData()..['products'] = [
      for (var i = 0; i < 3; i++)
        {'name': 'P$i', 'image': photo(i == 2 ? 9 : 5), 'description': 'texto largo ' * 500},
    ];
    final pack = packCloudCopy(data);
    expect(pack.photos.length, 2);
    expect(cloudPhotoKeys(pack.data), pack.photos.keys.toSet());
    expect(jsonEncode(pack.data).contains(photo(5)), false);
    expect(unpackCloudCopy(pack.data, {
      for (final e in pack.photos.entries) e.key: base64Encode(e.value),
    }), data);
  });
}
