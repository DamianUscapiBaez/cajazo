import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';

void main() {
  test('Atributos nuevos desactivados e independientes', () {
    final data = initialData();
    expect(data['sizesEnabled'], false);
    expect(data['colorsEnabled'], false);
    expect(defaultVariantValues.keys.every((t) => !variantTypeEnabled(data, t)), true);
    data[variantPreferenceKey('Peso')] = true;
    expect(variantTypeEnabled(data, 'Peso'), true);
    expect(variantTypeEnabled(data, 'Tamaño'), false);
    expect(defaultVariantValues.containsKey('Presentación'), false);
    data[variantPreferenceKey('Presentación')] = true;
    expect(variantTypeEnabled(data, 'Presentación'), false);
  });
}
