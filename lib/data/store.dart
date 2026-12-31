// GUÍA DE MANTENIMIENTO: Fuente de datos local. Shop.rows consulta colecciones, commit guarda cambios y move actualiza stock y Kardex. No cambies stock directamente.
// Cajita | Modelo de negocio y persistencia Sembast. Los importes se manejan en céntimos; las cantidades admiten tres decimales.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:sembast/blob.dart';
import 'package:sembast/sembast.dart';

import 'package:pos_pro/data/native.dart'
    if (dart.library.js_interop) 'package:pos_pro/data/browser.dart';

typedef Data = Map<String, dynamic>;
String productGroup(Data p) {
  final key = '${p['variantParent'] ?? ''}'.trim();
  return key.isEmpty ? '${p['sku']}' : key;
}
// Los atributos adicionales son un mapa por referencia. Los campos antiguos
// siguen siendo legibles y se conservan como espejo de compatibilidad.
Map<String, String> productAttributes(Data p) {
  final raw = p['variantAttributes'];
  if (raw is Map) {
    return {for (final e in raw.entries)
      if (e.value != null && '${e.value}'.trim().isNotEmpty && e.value != 'Sin especificar')
        '${e.key}': '${e.value}'.trim()};
  }
  final value = '${p['variantValue'] ?? ''}'.trim();
  if (value.isEmpty || value == 'Sin especificar') return {};
  return {'${p['variantType'] ?? ''}': value};
}

Data attributeChanges(Map<String, String> attributes) {
  final sorted = attributes.keys.toList()..sort();
  final ordered = <String, String>{for (final key in sorted) key: attributes[key]!};
  return {
    'variantAttributes': ordered,
    'variantType': ordered.keys.firstOrNull ?? '',
    'variantValue': ordered.values.firstOrNull ?? '',
  };
}

String productPresentation(Data p) => [
    ...productAttributes(p).values, p['size'], p['color']]
    .where((v) => v != null && v != '' && v != 'Sin especificar').join(' · ');
String productDisplayName(Data p) {
  final detail = productPresentation(p);
  return detail.isEmpty ? '${p['name']}' : '${p['name']} · $detail';
}

String date() => DateTime.now().toIso8601String().substring(0, 10);
String stamp() =>
    DateTime.now().toIso8601String().substring(0, 16).replaceFirst('T', ' ');
String uid() => DateTime.now().microsecondsSinceEpoch.toString();

/// Identificador aleatorio de 128 bits para operaciones de distintos equipos.
/// No reemplaza los números de ticket ni las claves locales existentes.
String newOperationId() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}
double number(dynamic v) {
  final n = double.tryParse('$v'.replaceAll(',', '.'));
  return n != null && n.isFinite ? n : 0;
}

/// Normaliza los códigos alternativos almacenados en el producto.
List<String> extraCodes(Data p) => (p['extraCodes'] ?? '')
    .toString()
    .split(RegExp(r'[;\n,]'))
    .map((v) => v.trim())
    .where((v) => v.isNotEmpty)
    .toList();

/// Reúne los identificadores que se usan para detectar colisiones y localizar productos.
Set<String> productCodes(Data p) => {
  (p['sku'] ?? '').toString().trim(),
  (p['barcode'] ?? '').toString().trim(),
  ...extraCodes(p),
}..remove('');
/// Códigos comerciales imprimibles: el SKU interno se conserva para búsquedas.
Set<String> labelCodes(Data p) => {
  (p['barcode'] ?? '').toString().trim(),
  ...extraCodes(p),
}..remove('');
/// Los que la persona reconoce: sin los que Cajita inventa al crear un producto.
Iterable<String> commercialCodes(Data p) =>
    labelCodes(p).where((code) => !RegExp(r'^POS\d+$').hasMatch(code));
/// Mantiene el formato de los movimientos históricos al unificar las entradas.
String stockMovementType(String type, String? reason) =>
    type == 'Entrada' && reason == 'Compra de mercancía' ? 'Compra' : type;
bool allowsBackorder(Data p) => p['allowBackorder'] == 'Sí';

/// Comprueba la fecha de vencimiento registrada en el producto.
bool isExpired(Data p) {
  final expiry = DateTime.tryParse((p['expiry'] ?? '').toString());
  return expiry != null && expiry.isBefore(DateTime.parse(date()));
}

/// Lotes persistidos dentro del producto; las cantidades usan milésimas.
String stockMode(Data p) =>
    (p['stockMode'] as String?) ??
    (productLots(p).isNotEmpty ? 'expiry' : 'simple');
bool tracksLots(Data p) => stockMode(p) != 'simple';

List<Data> productLots(Data p) => ((p['lots'] ?? []) as List).cast<Data>();
String lotSnapshot(Data lot) => jsonEncode(lot);
int lotUnits(dynamic value) => (number(value) * 1000).round();
String lotDisplayDate(dynamic value) {
  final d = DateTime.tryParse('${value ?? ''}');
  if (d == null) return 'Sin fecha';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

bool lotExpiringSoon(Data lot) {
  final d = DateTime.tryParse('${lot['fechaVencimiento'] ?? ''}');
  return d != null && !lotExpired(lot) && d.difference(DateTime.parse(date())).inDays <= 30;
}

bool lotExpired(Data l) {
  final expiry = DateTime.tryParse('${l['fechaVencimiento'] ?? ''}');
  return expiry != null && expiry.isBefore(DateTime.parse(date()));
}

int trackedUnits(Data p) =>
    productLots(p).fold<int>(0, (a, l) => a + lotUnits(l['cantidad']));
bool hasExpiry(Data p) => productLots(p).isNotEmpty
    ? productLots(p).any(
        (l) =>
            lotUnits(l['cantidad']) > 0 &&
            '${l['fechaVencimiento'] ?? ''}'.isNotEmpty,
      )
    : '${p['expiry'] ?? ''}'.isNotEmpty;
int availableLotUnits(Data p) =>
    (isExpired(p) ? 0 : max(0, lotUnits(p['stock']) - trackedUnits(p))) +
    productLots(p)
        .where((l) => !lotExpired(l))
        .fold<int>(0, (a, l) => a + lotUnits(l['cantidad']));

/// Comprueba disponibilidad teniendo en cuenta la configuración de venta sin stock.
bool stockAvailable(Data p, num amount) =>
    (tracksLots(p) || productLots(p).isNotEmpty)
    ? availableLotUnits(p) >= lotUnits(amount)
    : !isExpired(p) && (allowsBackorder(p) || number(p['stock']) >= amount);

/// Convierte un importe decimal a céntimos enteros para evitar errores de suma monetaria.
int cents(dynamic v) => (number(v) * 100).round();
/// Costo promedio en céntimos, con precisión interna superior a la de pantalla.
double inventoryCost(Data p) => p['averageCostCents'] == null
    ? cents(p['cost']).toDouble() : number(p['averageCostCents']);
double incomingAverage(Data p, num amount, int purchaseCost) {
  final old = max(0, number(p['stock']));
  return old + amount <= 0 ? purchaseCost.toDouble() :
      ((old * inventoryCost(p) + amount * purchaseCost) / (old + amount)).toDouble();
}
/// Tope de un importe escrito a mano (precio, fondo, movimiento), en céntimos.
/// Evita ceros de más. No aplica a totales, conteos de cierre ni abonos.
const maxMoney = 9999999;
final moneyPattern = RegExp(r'^\d{1,5}([.,]\d{1,2})?$');
final quantityPattern = RegExp(r'^\d{1,6}([.,]\d{1,3})?$');

String money(num n) => 'S/ ${(n / 100).toStringAsFixed(2)}';

/// Formatea cantidades con hasta tres decimales.
String qty(num n) => n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

/// Define los valores iniciales de un espacio de trabajo nuevo.
const defaultVariantValues = <String, List<String>>{
  'Tamaño': ['Pequeño', 'Mediano', 'Grande'],
  'Porción': ['Personal', 'Mediana', 'Familiar'],
  'Peso': ['180 g', '250 g', '360 g', '500 g', '600 g', '1 kg', '2 kg'],
  'Capacidad': ['250 ml', '500 ml', '1 L', '2 L'],
  'Sabor': ['Fresa', 'Vainilla', 'Chocolate'],
  'Aroma': ['Limón', 'Lavanda', 'Floral'],
};

// Las preferencias individuales prevalecen sobre el antiguo interruptor.
String variantPreferenceKey(String type) => 'variantEnabled:$type';
bool variantTypeEnabled(Data data, String type) =>
    defaultVariantValues.containsKey(type) &&
    data[variantPreferenceKey(type)] == true;

/// Preferencias de impresión; cada nuevo rótulo guarda su propia copia.
const shippingLabelFormats = ['A4', 'A5', 'A6', '100 × 150 mm', 'Ticket 80 mm'];

const shippingLabelDefaults = <String, String>{
  'format': 'A4',
  'perPage': '3', // rótulos que entran en una hoja A4
  'labelWidth': '85', // % del ancho de la hoja (A4 y A5)
  'showContact': 'Sí',
  'showDni': 'No',
};

Data shippingLabelPreferences(Data data) {
  final saved = data['shippingLabelSettings'];
  final result = <String, dynamic>{...shippingLabelDefaults};
  if (saved is Map) {
    if (shippingLabelFormats.contains(saved['format'])) {
      result['format'] = saved['format'];
    }
    if (const ['1', '2', '3', '4'].contains('${saved['perPage']}')) {
      result['perPage'] = '${saved['perPage']}';
    }
    final width = int.tryParse('${saved['labelWidth']}');
    if (width != null && width >= 60 && width <= 100) result['labelWidth'] = '$width';
    for (final key in ['showContact', 'showDni']) {
      if (const ['Sí', 'No'].contains(saved[key])) result[key] = saved[key];
    }
  }
  return result;
}

Data initialData() => {
  'revision': 0,
  'lotsEnabled': false,
  'variantsEnabled': false,
  'suppliersEnabled': false,
  'catalogEnabled': true, // clave anterior, conservada en copias
  'catalogOn': false,
  'catalogStockOnly': false,
  'variantValues': [
    for (final entry in defaultVariantValues.entries)
      for (final value in entry.value) {'type': entry.key, 'name': value},
  ],
  'subcategoriesEnabled': false,
  'theme': 'light',
  'brandColor': 'Azul cielo',
  'photoMode': 'light',
  'multiplePhotosEnabled': false,
  'realtimeEnabled': false,
  'company': {'name': 'Mi negocio'},
  'printer': {
    'name': 'Principal',
    'paper': '80 mm',
    'link': 'Sistema',
    'auto': 'No',
    'copies': 1,
    'cut': false,
  },
  'products': [],
  'log': [],
  'sales': [],
  'quotes': [],
  'receipts': [],
  'shippingLabels': [],
  'shippingLabelSettings': <String, dynamic>{...shippingLabelDefaults},
  'registerMoves': [],
  'sessions': [],
  'customers': [],
  'suppliers': [],
  'categories': [
    {'name': 'General'},
  ],
  'subcategories': [],
  'variantTypesEnabled': false,
  'sizesEnabled': false,
  'colorsEnabled': false,
  'productSizes': [
    for (final name in ['XS', 'S', 'M', 'L', 'XL', 'XXL']) {'name': name},
  ],
  'variantTypes': [
    for (final name in defaultVariantValues.keys) {'name': name},
  ],
  'productColors': [
    {'name': 'Azul', 'hex': '2563EB'},
    {'name': 'Negro', 'hex': '171717'},
    {'name': 'Blanco', 'hex': 'FFFFFF'},
  ],
  'units': [
    for (final name in [
      'Unidad',
      'Kg',
      'Paquete',
      'Caja',
      'Docena',
      'Gramo',
      'Litro',
      'Mililitro',
      'Metro',
    ])
      {'name': name},
  ],
  'brands': [
    {'name': 'Sin marca'},
  ],
  'boxes': [
    {'name': 'Caja principal', 'note': '', 'status': 'Activo'},
  ],
  'staff': [
    {'name': 'Administrador', 'role': 'Administrador', 'status': 'Activo'},
  ],
  'payments': [
    for (final n in ['Efectivo', 'Yape', 'Plin', 'Tarjeta', 'Transferencia'])
      {
        'name': n,
        'kind': n == 'Efectivo' ? 'Efectivo' : n == 'Tarjeta' ? 'Tarjeta' : 'Digital',
        'status': 'Activo',
      },
  ],
};

/// Mantiene las asignaciones de productos guardados en versiones anteriores.
Data normalizeVariants(Data data) {
  // Defaults aditivos: las copias anteriores conservan identificadores y
  // configuración de impresora, incluido cualquier campo desconocido.
  if (data['printer'] is Map) {
    data['printer'] = {...initialData()['printer'] as Map, ...data['printer'] as Map};
  }

  data['variantValues'] ??= initialData()['variantValues'];
  final types = List<Data>.from(data['variantTypes'] as List);
  for (final name in defaultVariantValues.keys) {
    if (!types.any((r) => r['name'] == name)) types.add({'name': name});
  }
  data['variantTypes'] = types;
  for (final (key, field) in [
    ('productSizes', 'size'),
    ('productColors', 'color'),
  ]) {
    final options = List<Data>.from(data[key] as List);
    data[key] = options;
    for (final p in (data['products'] as List).cast<Data>()) {
      final value = (p[field] ?? '').toString().trim();
      if (value.isNotEmpty &&
          value != 'Sin especificar' &&
          !options.any((r) => r['name'] == value)) {
        options.add({'name': value});
      }
    }
  }
  for (final p in (data['products'] as List).cast<Data>()) {
    p['stockMode'] = stockMode(p);
    p['lotsActive'] = tracksLots(p);
  }
  return data;
}

/// Negocio inventado de las prácticas de Cajita: vive en memoria y no se guarda.
const practiceWorkspace = 'practica';

/// Clave, en este equipo, de lo que había antes de restaurar una copia.
String restorePointKey(String workspace) => 'antes:$workspace';

/// Estado del negocio y operaciones de dominio. Centraliza las escrituras mediante commit.
class Shop {
  Data data = jsonDecode(jsonEncode(initialData()));
  bool get variantsEnabled => data['sizesEnabled'] == true || data['colorsEnabled'] == true || defaultVariantValues.keys.any((type) => variantTypeEnabled(data, type));
  bool get suppliersEnabled => data['suppliersEnabled'] == true;
  bool get catalogEnabled => data['catalogOn'] == true;
  bool get catalogStockOnly => data['catalogStockOnly'] == true;
  bool get subcategoriesEnabled => data['subcategoriesEnabled'] == true;
  Database? db;
  final String workspace;
  Shop({this.workspace = 'local'});
  bool get isPractice => workspace == practiceWorkspace;
  RecordRef<String, Map<String, Object?>> get record =>
      stringMapStoreFactory.store('pos').record(workspace);
  final records = stringMapStoreFactory.store('pos_records');
  final media = stringMapStoreFactory.store('pos_media_v1');
  // Imagen Base64 → clave en la base. Apunta a los mismos textos que `data`,
  // así un guardado no vuelve a decodificar ni a copiar las fotos.
  final _mediaKeys = <String, String>{};
  // Clave → imagen, solo mientras se lee: variantes con la misma foto la comparten.
  final _mediaReading = <String, String>{};
  final outbox = stringMapStoreFactory.store('pos_event_outbox');
  Future<void> load() async {
    db = await openLocal();
    data = await db!.transaction(readData);
  }

  /// Borra de este equipo todo lo de esta cuenta. No toca los otros espacios.
  Future<void> eraseLocal() async {
    if (db == null || workspace == 'local') return;
    final own = Finder(filter: Filter.equals('workspace', workspace));
    await db!.transaction((tx) async {
      final keys = [
        for (final key in await records.findKeys(tx)) if (key.startsWith('$workspace/')) key,
      ];
      await records.records(keys).delete(tx);
      await media.delete(tx, finder: own);
      await outbox.delete(tx, finder: own);
      await stringMapStoreFactory.store('pos_device').record(restorePointKey(workspace)).delete(tx);
      await record.delete(tx);
    });
    _mediaKeys.clear();
  }

  /// Reconstruye el estado local a partir de los registros persistidos.
  Future<Data> readData(DatabaseClient tx) async {
    final row = await record.get(tx);
    if (row == null) return jsonDecode(jsonEncode(initialData()));
    if (row['json'] is String) {
      final raw = jsonDecode(row['json'] as String) as Data;
      return normalizeVariants({
        ...initialData(),
        ...raw,
        'variantsEnabled': raw['variantsEnabled'] ?? (raw['sizesEnabled'] == true || raw['colorsEnabled'] == true || raw['variantTypesEnabled'] == true),
        'suppliersEnabled': raw['suppliersEnabled'] ?? (raw['suppliers'] is List && (raw['suppliers'] as List).isNotEmpty),
        'subcategoriesEnabled':
            raw['subcategoriesEnabled'] ??
            (raw['subcategories'] is List &&
                (raw['subcategories'] as List).isNotEmpty),
      });
    }
    final state = <String, dynamic>{...initialData(), ...row['meta'] as Map};
    final order = row['order'] as Map;
    for (final entry in order.entries) {
      final keys = (entry.value as List).cast<String>();
      final values = await records.records(keys).get(tx);
      if (values.any((v) => v == null))
        throw StateError('Copia local incompleta');
      state[entry.key] = [
        for (final value in values)
          jsonDecode(value!['value'] as String) as Data,
      ];
    }
    if (!(row['meta'] as Map).containsKey('subcategoriesEnabled')) {
      state['subcategoriesEnabled'] =
          (state['subcategories'] as List).isNotEmpty;
    }
    final meta = row['meta'] as Map;
    if (!meta.containsKey('variantsEnabled')) state['variantsEnabled'] = state['sizesEnabled'] == true || state['colorsEnabled'] == true || state['variantTypesEnabled'] == true;
    if (!meta.containsKey('suppliersEnabled')) state['suppliersEnabled'] = (state['suppliers'] as List).isNotEmpty;
    _mediaReading.clear();
    try {
      return normalizeVariants(await _restoreMedia(tx, state) as Data);
    } finally {
      _mediaReading.clear();
    }
  }

  // Las imágenes se guardan una sola vez por negocio, separadas de los registros.
  // La interfaz y los respaldos conservan el formato anterior en memoria.
  Future<dynamic> _restoreMedia(DatabaseClient tx, dynamic value) async {
    if (value is Map) {
      if (value.length == 1 && value['_mediaRef'] is String) {
        final key = value['_mediaRef'] as String;
        if (!key.startsWith('$workspace/')) throw StateError('Referencia de imagen inválida');
        final shared = _mediaReading[key];
        if (shared != null) return shared;
        final row = await media.record(key).get(tx);
        final bytes = row?['bytes'];
        if (bytes is! Blob) throw StateError('Imagen local no encontrada');
        final raw = base64Encode(bytes.bytes);
        _mediaReading[key] = raw;
        _mediaKeys[raw] = key;
        return raw;
      }
      return <String, dynamic>{for (final e in value.entries) '${e.key}': await _restoreMedia(tx, e.value)};
    }
    if (value is List) return [for (final v in value) await _restoreMedia(tx, v)];
    return value;
  }

  Future<dynamic> _packMedia(DatabaseClient tx, dynamic value,
      Set<String> stored, Set<String> used, {String field = ''}) async {
    if (value is Map) {
      return <String, dynamic>{for (final e in value.entries)
        '${e.key}': await _packMedia(tx, e.value, stored, used, field: '${e.key}')};
    }
    if (value is List) return [for (final v in value) await _packMedia(tx, v, stored, used, field: field)];
    if (value is String && value.isNotEmpty &&
        const {'image', 'galleryImages', 'companyLogo', 'originalImage'}.contains(field)) {
      // Una clave solo vale si su imagen sigue en la base.
      final ready = _mediaKeys[value];
      if (ready != null && stored.contains(ready)) {
        used.add(ready);
        return {'_mediaRef': ready};
      }
      final raw = value.startsWith('data:') ? value.split(',').last : value;
      final List<int> decoded;
      try { decoded = base64Decode(raw); } on FormatException { return value; }
      final bytes = Uint8List.fromList(decoded);
      final canonical = base64Encode(bytes);
      var key = _mediaKeys[canonical];
      if (key == null || !stored.contains(key)) {
        key = '$workspace/${uid()}-${stored.length}';
        await media.record(key).put(tx, {'workspace': workspace, 'bytes': Blob(bytes)});
        stored.add(key);
        _mediaKeys[canonical] = key;
      }
      _mediaKeys[value] = key;
      used.add(key);
      return {'_mediaRef': key};
    }
    return value;
  }

  List<Data> rows(String key) => (data[key] as List).cast<Data>();
  List<String> names(String key) => [
    for (final p in rows(key))
      if (p['status'] != 'Inactivo') p['name'] as String,
  ];
  Data? find(String key, String name) =>
      rows(key).where((p) => p['name'] == name).firstOrNull;

  /// Genera un identificador interno Code 128, sin colisiones locales.
  String newBarcode({Set<String> reserved = const {}}) {
    var n = DateTime.now().microsecondsSinceEpoch;
    while (product('POS$n') != null || reserved.contains('POS$n')) {
      n++;
    }
    return 'POS$n';
  }

  Data? product(String code) => rows('products')
      .where(
        (p) => code.trim().isNotEmpty && productCodes(p).contains(code.trim()),
      )
      .firstOrNull;
  Data? session(String box) =>
      rows('sessions')
          .where((p) => p['box'] == box && p['end'] == null)
          .firstOrNull;
  List<Data> get alerts =>
      rows('products')
          .where((p) => p['archived'] != true && warning(p).isNotEmpty)
          .toList();

  /// Comprueba si el producto puede eliminarse sin afectar su historial.
  bool canDeleteProduct(Data p) =>
      number(p['stock']) == 0 &&
      !rows('log').any((m) => m['sku'] == p['sku']) &&
      !rows('quotes').any((q) => (q['cart'] as Map).containsKey(p['sku'])) &&
      !rows('sales').any(
        (sale) => ((sale['lines'] as List?) ?? const []).any(
          (l) => l['sku'] == p['sku'],
        ),
      );

  /// Retira el producto según su historial; conserva las referencias comerciales necesarias.
  void retireProduct(Data p) {
    if (canDeleteProduct(p)) {
      rows('products').remove(p);
    } else {
      p['archived'] = true;
      p['image'] = '';
      p.remove('galleryImages');
      p.remove('originalImage');
    }
  }

  /// Activa el control sin convertir stock antiguo en lotes ficticios.
  void setLotsEnabled(bool enabled) {
    data['lotsEnabled'] = enabled;
    // El interruptor habilita la configuración; no altera lotes existentes.
  }

  void setStockMode(Data p, String mode) {
    if (!['simple', 'lots', 'expiry'].contains(mode))
      throw StateError('Modo inválido');
    if (mode != 'simple' && data['lotsEnabled'] != true)
      throw StateError('Activa lotes en Ajustes');
    if (mode == 'simple' && trackedUnits(p) > 0)
      throw StateError('Existen lotes con saldo');
    if (mode != 'simple' && number(p['stock']) < 0)
      throw StateError('Regulariza el saldo negativo');
    p['stockMode'] = mode;
    p['lotsActive'] = mode != 'simple';
  }

  String warning(Data p) {
    final stock = number(p['stock']);
    final expiry = DateTime.tryParse(p['expiry'] ?? '');
    return [
      if (stock <= 0)
        'Agotado'
      else if (stock <= number(p['min']))
        'Stock bajo'
      else if (number(p['max']) > 0 && stock > number(p['max']))
        'Exceso',
      if (productLots(p)
          .any((l) => lotUnits(l['cantidad']) > 0 && lotExpired(l)))
        'Lote vencido',
      if (productLots(p).any((l) {
        final d = DateTime.tryParse('${l['fechaVencimiento']}');
        return lotUnits(l['cantidad']) > 0 &&
            d != null &&
            !lotExpired(l) &&
            d.difference(DateTime.parse(date())).inDays <= 30;
      }))
        'Lote próximo a vencer',
      if ((p['lotsActive'] != true || lotUnits(p['stock']) > trackedUnits(p)) &&
          expiry != null &&
          stock > 0 &&
          expiry.difference(DateTime.parse(date())).inDays <= 30)
        expiry.isBefore(DateTime.parse(date()))
            ? 'Vencido'
            : 'Vence ${p['expiry']}',
    ].join(' · ');
  }

  bool _committing = false;

  /// Copia de seguridad en memoria para deshacer. Duplica mapas y listas, pero
  /// comparte los textos (las fotos en Base64), que son inmutables.
  static dynamic _snapshot(dynamic value) => switch (value) {
    Map() => <String, dynamic>{
      for (final e in value.entries) '${e.key}': _snapshot(e.value),
    },
    List() => <dynamic>[for (final v in value) _snapshot(v)],
    _ => value,
  };

  /// Aplica cambios y valida códigos únicos. Persiste en una transacción y restaura la memoria si falla; la revisión evita sobrescribir cambios de otra ventana.
  Future<void> commit(void Function() edit, {String? event}) async {
    if (_committing)
      throw StateError('Hay otra operación en curso. Intenta de nuevo.');
    // Capturar la revisión antes de editar: restaurar una copia nunca
    // puede cambiar la revisión esperada de la base local.
    final revision = data['revision'] as int;
    final before = _snapshot(data) as Data;
    _committing = true;
    try {
      edit();
      for (final p in rows('products')) {
        p.remove('originalImage');
      }
      final codes = <String>{};
      for (final p in rows('products')) {
        if ((p['sku'] ?? '').toString().trim().isEmpty ||
            productCodes(p).any((code) => !codes.add(code))) {
          throw StateError('SKU o código de barras duplicado');
        }
      }
      for (final p in rows('products')) {
        if (trackedUnits(p) > max(0, lotUnits(p['stock'])) ||
            productLots(p).any((l) => number(l['cantidad']) < 0)) {
          throw StateError('Saldo de lotes incompatible con stock');
        }
      }
      data['revision'] = revision + 1;
      if (db != null) {
        var live = <String>{};
        await db!.transaction((tx) async {
          final old = await record.get(tx);
          if ((old?['revision'] ?? 0) != revision)
            throw StateError(
              'Otra ventana guardó cambios. Recarga la aplicación.',
            );
          final previousMedia = await media.findKeys(tx,
            finder: Finder(filter: Filter.equals('workspace', workspace)));
          final stored = previousMedia.toSet();
          final used = <String>{};
          final meta = <String, Object?>{}, order = <String, List<String>>{};
          final oldOrder = (old?['order'] as Map?) ?? {};
          for (final entry in data.entries) {
            if (entry.value is! List) {
              meta[entry.key] = await _packMedia(tx, entry.value, stored, used, field: entry.key);
              continue;
            }
            final keys = <String>[];
            final seen = <String>{};
            final values = <String, Map<String, Object?>>{};
            for (final row in rows(entry.key)) {
              // Do not trust identifiers supplied by an imported backup.
              final id = (row['_id'] ?? '').toString();
              if (!RegExp(r'^\d{10,24}-\d+$').hasMatch(id) ||
                  seen.contains('$workspace/${entry.key}/$id')) {
                row['_id'] = '${uid()}-${keys.length}';
              }
              final key = '$workspace/${entry.key}/${row['_id']}';
              keys.add(key);
              seen.add(key);
              values[key] = {'value': jsonEncode(await _packMedia(tx, row, stored, used))};
            }
            order[entry.key] = keys;
            final priorKeys = ((oldOrder[entry.key] ?? []) as List)
                .cast<String>();
            final existing = await records.records(keys).get(tx);
            for (int i = 0; i < keys.length; i++) {
              if (existing[i]?['value'] != values[keys[i]]!['value']) {
                await records.record(keys[i]).put(tx, values[keys[i]]!);
              }
            }
            final removed = priorKeys
                .where((k) => !values.containsKey(k))
                .toList();
            if (removed.isNotEmpty) await records.records(removed).delete(tx);
          }
          for (final key in previousMedia) {
            if (!used.contains(key)) await media.record(key).delete(tx);
          }
          live = used;
          await record.put(tx, {
            'revision': revision + 1,
            'meta': meta,
            'order': order,
          });
          if (event != null &&
              workspace != 'local' &&
              data['realtimeEnabled'] == true) {
            final id = '${uid()}-${Random.secure().nextInt(1 << 31)}';
            await outbox.record(id).put(tx, {
              'workspace': workspace,
              'kind': event,
              'at': stamp(),
            });
          }
        });
        // Suelta las fotos que ya no usa ningún registro.
        _mediaKeys.removeWhere((_, key) => !live.contains(key));
      }
    } catch (_) {
      data = before;
      rethrow;
    } finally {
      _committing = false;
    }
  }

  /// Actualiza existencias y registra el movimiento en Kardex. Solo una venta autorizada puede dejar stock negativo.
  void move(
    Data p,
    num amount,
    String type, {
    String note = '',
    String supplier = '',
    String doc = '',
    int? cost,
    Data? lot,
    String? saleSyncId,
    List<Data>? selectedLots,
  }) {
    if (!amount.isFinite || (amount * 1000 - lotUnits(amount)).abs() > 0.00001)
      throw StateError('Cantidad inválida');
    final balance = ((number(p['stock']) + amount) * 1000).round() / 1000;
    if (balance < -0.00001 &&
        amount < 0 &&
        !(type == 'Venta' && allowsBackorder(p))) {
      throw StateError('Stock insuficiente');
    }
    final active = tracksLots(p);
    final previousCost = inventoryCost(p);
    final purchaseCost = cost ?? cents(p['cost']);
    if (purchaseCost < 0) throw StateError('Costo inválido');
    if (amount > 0 && !active) {
      final average = incomingAverage(p, amount, purchaseCost);
      p['averageCostCents'] = average;
      p['cost'] = (average / 100).toStringAsFixed(2);
    }
    if (amount > 0) p['lastPurchaseCost'] = (purchaseCost / 100).toStringAsFixed(2);
    p['lotsActive'] = active;
    final lots = productLots(p);
    final allocations = <Data>[];
    if (amount > 0 && active) {
      if (lot == null)
        throw StateError('Registra el lote y vencimiento de la entrada');
      final expiry = DateTime.tryParse('${lot['fechaVencimiento']}');
      final code = '${lot['numeroLote'] ?? ''}'.trim();
      if (code.isEmpty ||
          (stockMode(p) == 'expiry' && expiry == null) ||
          (expiry != null &&
              expiry.toIso8601String().substring(0, 10) !=
                  lot['fechaVencimiento'])) {
        throw StateError('Lote o fecha inválidos');
      }
      if (number(p['stock']) < 0)
        throw StateError(
          'Regulariza el stock negativo antes de ingresar lotes',
        );
      final snapshot = lot['existingSnapshot'];
      final existing = snapshot == null ? null : lots.where((l) => lotSnapshot(l) == snapshot).firstOrNull;
      if (snapshot != null && existing == null) throw StateError('El lote cambió. Selecciónalo nuevamente');
      final row = <String, dynamic>{
        'numeroLote': code,
        'fechaVencimiento': lot['fechaVencimiento'] ?? '',
        'lotId': newOperationId(),
        'fechaIngreso': date(),
        'cantidad': qty(amount),
        'costoUnitario': purchaseCost,
      };
      if (existing != null && number(existing['costoUnitario']).round() == purchaseCost) {
        existing['cantidad'] = qty((lotUnits(existing['cantidad']) + lotUnits(amount)) / 1000);
        allocations.add({...existing, 'cantidad': qty(amount)});
      } else {
        lots.add(row);
        allocations.add({...row});
      }
      p['lots'] = lots;
    } else if (amount < 0 && (active || lots.isNotEmpty)) {
      var remaining = -lotUnits(amount);
      final ordered = [...lots]
        ..sort((a, b) {
          final c =
              ('${a['fechaVencimiento'] ?? ''}'.isEmpty
                      ? '9999-12-31'
                      : '${a['fechaVencimiento']}')
                  .compareTo(
                    '${b['fechaVencimiento'] ?? ''}'.isEmpty
                        ? '9999-12-31'
                        : '${b['fechaVencimiento']}',
                  );
          return stockMode(p) == 'expiry' && c != 0
              ? c
              : '${a['fechaIngreso']}'.compareTo('${b['fechaIngreso']}');
        });
      final legacy = type == 'Venta' && isExpired(p)
          ? 0
          : max(0, lotUnits(p['stock']) - trackedUnits(p));
      if (type == 'Venta' && availableLotUnits(p) < remaining)
        throw StateError('Stock no vencido insuficiente');
      if (selectedLots != null) {
        final used = <int>{};
        for (final selection in selectedLots) {
          final index = selection['index'] as int;
          if (index < 0 || index >= lots.length || !used.add(index)) {
            throw StateError('Selección de lote inválida');
          }
          final l = lots[index];
          final take = lotUnits(selection['cantidad']);
          if (selection['snapshot'] != lotSnapshot(l) || take <= 0 ||
              take > remaining || take > lotUnits(l['cantidad']) ||
              (type == 'Venta' && lotExpired(l))) {
            throw StateError('El lote cambió o no tiene saldo disponible');
          }
          l['cantidad'] = qty((lotUnits(l['cantidad']) - take) / 1000);
          allocations.add({...l, 'cantidad': qty(take / 1000)});
          remaining -= take;
        }
        if (remaining != 0) throw StateError('Completa la cantidad por lotes');
      }
      for (final l in ordered) {
        if (remaining == 0) break;
        if (type == 'Venta' && lotExpired(l)) continue;
        final take = min(remaining, lotUnits(l['cantidad']));
        if (take <= 0) continue;
        l['cantidad'] = qty((lotUnits(l['cantidad']) - take) / 1000);
        allocations.add({...l, 'cantidad': qty(take / 1000)});
        remaining -= take;
      }
      if (active && remaining > legacy)
        throw StateError('Stock disponible insuficiente');
    }
    if (active && amount > 0) {
      // El costo de referencia no reemplaza los costos de los lotes.
      if (p['averageCostCents'] == null) p['averageCostCents'] = previousCost;
      p['cost'] = (purchaseCost / 100).toStringAsFixed(2);
    }
    final allocatedQty = allocations.fold<double>(0, (sum, l) => sum + number(l['cantidad']));
    final allocatedCost = allocations.fold<double>(0, (sum, l) => sum + number(l['cantidad']) * number(l['costoUnitario']));
    final movementCost = amount > 0 ? purchaseCost.toDouble() :
        amount < 0 ? (allocatedCost + max(0, -amount - allocatedQty) * previousCost) / -amount : previousCost;
    p['stock'] = qty(balance.abs() < 0.00001 ? 0 : balance);
    rows('log').insert(0, {
      'syncId': newOperationId(),
      if (saleSyncId != null) 'saleSyncId': saleSyncId,
      'at': stamp(),
      'sku': p['sku'],
      'name': p['name'],
      'type': type,
      'delta': qty(amount),
      'balance': p['stock'],
      'cost': movementCost.round(),
      'totalCost': (movementCost * amount.abs()).round(),
      'averageCostCents': inventoryCost(p),
      'note': note,
      'supplier': supplier,
      'doc': doc,
      'unit': p['unit'],
      if (allocations.isNotEmpty) 'lots': allocations,
    });
  }

  /// Prioriza precio mayorista cuando corresponde, después oferta válida y finalmente precio normal.
  int unitPrice(Data p, num quantity) {
    if (p['wholesaleEnabled'] != 'No' &&
        cents(p['wholesale']) > 0 &&
        number(p['wholesaleMin']) > 0 &&
        quantity >= number(p['wholesaleMin']))
      return cents(p['wholesale']);
    final offer = cents(p['offerPrice']);
    if (p['offerEnabled'] == 'Sí' && offer > 0 && offer <= cents(p['price']))
      return offer;
    return cents(p['price']);
  }

  /// Calcula el subtotal en céntimos y redondea al entero más cercano.
  int lineTotal(Data p, num quantity) =>
      (unitPrice(p, quantity) * quantity).round();

  /// Registra un abono a una deuda y actualiza el efectivo de caja solo si el medio es efectivo.
  void collect(Data sale, String box, String method, int amount) {
    final shift = session(box);
    if (shift == null ||
        !names('payments').contains(method) ||
        amount <= 0 ||
        amount > (sale['balance'] ?? 0))
      throw StateError('Revisa caja e importe');
    sale['balance'] -= amount;
    recordShiftPayment(shift, method, amount, key: 'collections');
    if (method == 'Efectivo' || find('payments', method)?['kind'] == 'Efectivo') {
      shift['cash'] += amount;
    }
    rows('receipts').insert(0, {
      'syncId': newOperationId(),
      if (sale['syncId'] is String) 'saleSyncId': sale['syncId'],
      'sale': sale['id'],
      'sessionId': shift['shiftId'] ?? shift['_id'],
      'sessionStart': shift['start'],
      'at': stamp(),
      'box': box,
      'method': method,
      'amount': amount,
      'customer': sale['customer'],
    });
  }

  /// Registra ingresos o retiros de efectivo sin permitir saldo negativo.
  void recordShiftPayment(Data shift, String method, int amount, {String key = 'paymentTotals'}) {
    final totals = Map<String, dynamic>.from(shift[key] as Map? ?? {});
    totals[method] = number(totals[method]).toInt() + amount;
    shift[key] = totals;
  }

  int expectedMethod(Data shift, String method) {
    if (method == 'Efectivo' || find('payments', method)?['kind'] == 'Efectivo') return number(shift['cash']).toInt();
    return ['openingMethods', 'paymentTotals', 'collections', 'methodMoves'].fold<int>(0, (a, k) => a + number((shift[k] as Map?)?[method]).toInt());
  }

  void cashMove(String box, int amount, String note, {String method = 'Efectivo', String? type}) {
    final shift = session(box);
    if (shift == null || method.toLowerCase() == 'tarjeta' || find('payments', method)?['kind'] == 'Tarjeta' || (method != 'Efectivo' && !names('payments').contains(method)) || amount == 0 || expectedMethod(shift, method) + amount < 0)
      throw StateError('Saldo de caja insuficiente');
    if (method == 'Efectivo' || find('payments', method)?['kind'] == 'Efectivo') shift['cash'] += amount;
    recordShiftPayment(shift, method, amount, key: 'methodMoves');
    rows('registerMoves')
        .insert(0, {'syncId': newOperationId(), 'box': box, 'at': stamp(), 'amount': amount, 'note': note, 'method': method, 'type': type ?? (amount > 0 ? 'Ingreso' : 'Egreso'), 'sessionId': shift['shiftId'] ?? shift['_id'], 'sessionStart': shift['start']});
  }

  // Reversión atómica: no reconstruye lotes por aproximación.
  void voidSale(Data sale, String reason, {bool restoreStock = true}) {
    if (sale['voided'] == true || isCreditSale(sale) || reason.trim().isEmpty) {
      throw StateError('Venta no anulable o motivo vacío');
    }
    final shift = session('${sale['box']}');
    if (shift == null || sale['sessionId'] == null ||
        sale['sessionId'] != (shift['shiftId'] ?? shift['_id'])) {
      throw StateError('La caja original debe estar abierta');
    }
    if (rows('quotes').any((q) => q['sale'] == sale['id'])) {
      throw StateError('La venta procede de una cotización; requiere revisión');
    }
    final payments = Map<String, dynamic>.from(sale['payments'] as Map);
    for (final e in payments.entries) {
      final amount = number(e.value).round();
      if (expectedMethod(shift, e.key) < amount ||
          number((shift['paymentTotals'] as Map?)?[e.key]) < amount) {
        throw StateError('Saldo insuficiente para devolver el pago');
      }
    }
    for (final raw in sale['lines'] as List) {
      final line = Map<String, dynamic>.from(raw as Map);
      if (line['variable'] == true || !restoreStock) continue;
      final p = rows('products').where((p) => p['sku'] == line['sku']).firstOrNull;
      if (p == null) throw StateError('Producto original no disponible');
      final allocations = (line['lots'] as List? ?? []).cast<Map>();
      final units = lotUnits(line['qty']);
      if (tracksLots(p) && allocations.fold<int>(0, (a,l) => a + lotUnits(l['cantidad'])) != units) {
        throw StateError('No se pueden identificar todos los lotes originales');
      }
      for (final l in allocations) {
        final id = l['lotId'];
        final matches = productLots(p).where((v) => id != null ? v['lotId'] == id :
          v['numeroLote'] == l['numeroLote'] && v['fechaIngreso'] == l['fechaIngreso'] &&
          v['fechaVencimiento'] == l['fechaVencimiento'] && v['costoUnitario'] == l['costoUnitario']).toList();
        if (matches.length != 1) throw StateError('Lote original no identificable');
        final target = matches.single;
        target['cantidad'] = qty((lotUnits(target['cantidad']) + lotUnits(l['cantidad'])) / 1000);
      }
      if (!tracksLots(p) && allocations.isEmpty) {
        final cost = (number(line['cost']) * 1000 / units).round();
        final average = incomingAverage(p, units / 1000, cost);
        p['averageCostCents'] = average;
        p['cost'] = (average / 100).toStringAsFixed(2);
      }
      p['stock'] = qty((lotUnits(p['stock']) + units) / 1000);
      rows('log').insert(0, {'syncId': newOperationId(), 'saleSyncId': sale['syncId'],
        'at': stamp(), 'sku': p['sku'], 'name': p['name'], 'type': 'Anulación de venta',
        'delta': qty(units / 1000), 'balance': p['stock'], 'unit': p['unit'],
        'totalCost': line['cost'], 'cost': (number(line['cost']) * 1000 / units).round(),
        'note': reason, 'lots': allocations});
    }
    for (final e in payments.entries) {
      final amount = number(e.value).round();
      recordShiftPayment(shift, e.key, -amount);
      if (e.key == 'Efectivo' || find('payments', e.key)?['kind'] == 'Efectivo') {
        shift['cash'] = number(shift['cash']).round() - amount;
      }
    }
    shift['total'] = number(shift['total']).round() - number(sale['total']).round();
    sale['voided'] = true;
    sale['voidedAt'] = stamp();
    sale['voidReason'] = reason.trim();
    sale['stockRestored'] = restoreStock;
    sale['lossCost'] = restoreStock ? 0 : (sale['lines'] as List).fold<int>(0, (a, l) => a + number(l['cost']).round());
  }

  /// Valida caja, cantidades, precios y pagos antes de descontar stock. Debe invocarse dentro de commit para guardar la operación de forma atómica.
  Data sell(
    Map<String, num> cart,
    String box,
    String seller,
    String customer,
    Map<String, int> payments, {
    bool credit = false,
    String? quoteId,
    int discount = 0,
    String note = '',
    Map<String, Data> variable = const {},
    int? received,
    Map<String, List<Data>> selectedLots = const {},
    Map<String, String> references = const {},
  }) {
    final shift = session(box);
    if (shift == null || cart.isEmpty) {
      throw StateError('Abre la caja y agrega productos');
    }
    final lines = <Data>[];
    int total = 0, cash = 0;
    for (final item in cart.entries) {
      final p = variable[item.key] ?? rows('products').where((p) => p['sku'] == item.key).firstOrNull;
      if (p?['archived'] == true) throw StateError('Producto archivado');
      if (p == null ||
          !item.value.isFinite ||
          item.value <= 0 ||
          !stockAvailable(p, item.value) ||
          (item.value * 1000 - (item.value * 1000).round()).abs() > 0.00001) {
        throw StateError('Stock insuficiente');
      }
      final sub = lineTotal(p, item.value);
      if (sub <= 0) throw StateError('Importe de línea debe ser positivo');
      total += sub;
      lines.add({
        'name': productDisplayName(p),
        'variable': variable.containsKey(item.key),
        'unit': p['unit'],
        'sku': item.key,
        'qty': item.value,
        'amount': sub,
        'cost': (inventoryCost(p) * item.value).round(),
        'unitPrice': unitPrice(p, item.value),
      });
    }
    final subtotal = total;
    if (discount < 0 || discount >= subtotal) throw StateError('Descuento inválido');
    total -= discount;
    final paid = payments.values.fold<int>(0, (s, v) => s + v);
    if ((credit
            ? paid > total ||
                  customer == 'Público general' ||
                  !names('customers').contains(customer)
            : paid != total) ||
        payments.values.any((v) => v <= 0)) {
      throw StateError('Revisa los importes');
    }
    for (final item in payments.entries) {
      if (!names('payments').contains(item.key)) {
        throw StateError('Método inactivo');
      }
      if (item.key == 'Efectivo' || find('payments', item.key)?['kind'] == 'Efectivo') cash += item.value;
    }
    if (received != null && received < cash) throw StateError('Efectivo insuficiente');
    final quote = quoteId == null
        ? null
        : rows('quotes')
              .where((q) => q['id'] == quoteId && q['status'] == 'Pendiente')
              .firstOrNull;
    if (quoteId != null && quote == null)
      throw StateError('La cotización ya no está pendiente');
    final id =
        rows('sales')
            .fold<int>(0, (maxId, sale) => max(maxId, (sale['id'] as int))) +
        1;
    final saleSyncId = newOperationId();
    // Código que ve el cliente en Yape o Plin; ayuda a ubicar el pago después.
    final refs = <String, String>{
      for (final e in references.entries)
        if (payments.containsKey(e.key) && e.value.trim().isNotEmpty)
          e.key: e.value.trim().substring(0, min(20, e.value.trim().length)),
    };
    for (final line in lines) {
      if (line['variable'] == true) continue;
      /// Actualiza existencias y registra el movimiento en Kardex. Solo una venta autorizada puede dejar stock negativo.
      move(
        product(line['sku'])!,
        -(line['qty'] as num),
        'Venta',
        note: '#$id · $seller · $box',
        saleSyncId: saleSyncId,
        selectedLots: selectedLots[line['sku']],
      );
      line['cost'] = rows('log').first['totalCost'];
      final allocations = rows('log').first['lots'] as List?;
      if (allocations != null) {
        line['lots'] = allocations;

      }
    }
    for (final e in payments.entries) { recordShiftPayment(shift, e.key, e.value); }
    shift['cash'] += cash;
    shift['total'] += total;
    final sale = <String, dynamic>{
      'id': id,
      'syncId': saleSyncId,
      'sessionId': shift['shiftId'] ?? shift['_id'],
      'sessionStart': shift['start'],
      'at': stamp(),
      'box': box,
      'seller': seller,
      'customer': customer,
      'payments': Map<String, int>.of(payments),
      if (refs.isNotEmpty) 'paymentRefs': refs,
      'subtotal': subtotal,
      'discount': discount,
      'note': note,
      if (received != null) 'received': received,
      if (received != null) 'change': received - cash,
      'total': total,
      'balance': total - paid,
      'credit': credit,
      'lines': lines,
      'company': Map.of(data['company'] as Data),
    };
    if (quote != null) {
      quote['status'] = 'Convertida';
      quote['sale'] = id;
    }
    rows('sales').insert(0, sale);
    return sale;
  }
}

/// Historical credits retain their original payment snapshot even after collection.
bool isCreditSale(Data sale) {
  if (sale['credit'] == true) return true;
  if (sale['credit'] == false) return false;
  if (number(sale['balance']) > 0) return true;
  final payments = sale['payments'];
  return payments is Map && number(sale['total']) >
      payments.values.fold<double>(0, (sum, v) => sum + number(v));
}
