import 'package:pos_pro/data/store.dart';

/// Única política de alta/edición de contactos para ventas, créditos y CRUD.
/// Conserva nombres históricos, campos desconocidos e identificadores Sembast.
class ContactRepository {
  final Shop shop;
  final Future<bool> Function(void Function()) commit;
  const ContactRepository(this.shop, this.commit);

  static const reserved = {
    'público general', 'todas', 'sin dividir', 'sin categoría',
    'sin subcategoría', 'sin marca', 'sin proveedor',
  };

  List<Data> rows(String collection) => shop.rows(collection);
  List<String> customerNames() => shop.names('customers').toSet().toList();

  Data? resolve(String collection, Data old) => rows(collection).where((r) =>
    old['_id'] != null ? r['_id'] == old['_id'] : r['name'] == old['name']
  ).firstOrNull;

  bool hasHistory(Data row) =>
    shop.rows('sales').any((r) => r['customer'] == row['name']) ||
    shop.rows('quotes').any((r) => r['customer'] == row['name']);

  String? validate(String collection, Data values, {Data? old}) {
    final name = '${values['name'] ?? ''}'.trim();
    final current = old == null ? null : resolve(collection, old);
    if (old != null && current == null) return 'El contacto ya no existe.';
    if (name.isEmpty) return 'Escribe el nombre.';
    if (name.length > 120) return 'Máximo 120 caracteres.';
    if (reserved.contains(name.toLowerCase())) return 'Nombre reservado.';
    if (rows(collection).any((r) => !identical(r, current) &&
      '${r['name']}'.trim().toLowerCase() == name.toLowerCase())) {
      return 'Ya existe un contacto con ese nombre.';
    }
    if (collection == 'customers' && current != null &&
        current['name'] != name && hasHistory(current)) {
      return 'El nombre tiene movimientos históricos. Puedes editar los demás datos.';
    }
    final email = '${values['email'] ?? ''}'.trim();
    if (email.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Correo inválido.';
    }
    return null;
  }

  Future<bool> upsert(String collection, Data values, {Data? old}) async {
    if (validate(collection, values, old: old) != null) return false;
    return commit(() {
      final issue = validate(collection, values, old: old);
      if (issue != null) throw StateError(issue);
      final next = <String, dynamic>{
        'name': '${values['name']}'.trim(),
        for (final key in ['phone', 'email', 'address', 'document', 'note'])
          key: '${values[key] ?? ''}'.trim(),
        'docType': values['docType'] ?? 'Sin documento',
      };
      if (old == null) {
        rows(collection).add(next);
      } else {
        resolve(collection, old)!.addAll(next);
      }
    });
  }

  Future<bool> remove(String collection, Data old) => commit(() {
    final current = resolve(collection, old);
    if (current == null) throw StateError('El contacto ya no existe.');
    if (collection == 'customers' && hasHistory(current)) {
      throw StateError('El cliente tiene movimientos históricos.');
    }
    rows(collection).remove(current);
  });
}
