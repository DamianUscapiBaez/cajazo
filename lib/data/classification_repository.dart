// GUÍA DE MANTENIMIENTO: Reglas de clasificación independientes de Flutter. Nunca escribe fuera de commit.
// Reglas de clasificación independientes de Flutter. Nunca escribe fuera de commit.
import 'store.dart';

typedef CommitChanges = Future<bool> Function(void Function());

enum ClassificationKind {
  category('categories', 'Categorías', 'categoría', 'category'),
  subcategory('subcategories', 'Subcategorías', 'subcategoría', 'subcategory'),
  brand('brands', 'Marcas', 'marca', 'brand'),
  unit('units', 'Unidades de medida', 'unidad', 'unit');

  final String collection, title, singular, field;
  const ClassificationKind(
    this.collection,
    this.title,
    this.singular,
    this.field,
  );
}

class ClassificationRepository {
  final Shop shop;
  final CommitChanges commit;
  const ClassificationRepository(this.shop, this.commit);

  List<Data> rows(ClassificationKind kind) => shop.rows(kind.collection);
  List<String> names(ClassificationKind kind, {String? parent}) => [
    for (final row in rows(kind))
      if (row['status'] != 'Inactivo' &&
          (parent == null ||
              kind != ClassificationKind.subcategory ||
              row['parent'] == parent))
        row['name'].toString(),
  ];

  static const _reservedNames = {
    'sin categoría',
    'sin subcategoría',
    'sin marca',
    'sin especificar',
    'todas',
    'sin dividir',
  };

  String? validate(
    ClassificationKind kind,
    String name, {
    String? original,
    String? parent,
  }) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return 'Escribe un nombre';
    if (name.length > 80) return 'Máximo 80 caracteres';
    if (_reservedNames.contains(normalized) && name.trim() != original)
      return 'Nombre reservado';
    if (rows(kind).any(
      (r) =>
          r['name'] != original &&
          r['name'].toString().toLowerCase() == normalized,
    ))
      return 'Nombre ya registrado';
    if (kind == ClassificationKind.subcategory &&
        !names(ClassificationKind.category).contains(parent))
      return 'Selecciona una categoría';
    return null;
  }

  /// Valida las altas de un árbol antes de modificar la base de datos.
  /// Los nombres de subcategoría siguen siendo únicos en todo el negocio.
  String? validateCategoryTree(
    String name,
    List<String> children, {
    String? original,
  }) {
    final issue = validate(
      ClassificationKind.category,
      name,
      original: original,
    );
    if (issue != null) return issue;
    if (original != null &&
        !rows(ClassificationKind.category).any((r) => r['name'] == original)) {
      return 'La categoría ya no existe';
    }
    return validateNewChildren(children);
  }

  String? validateNewChildren(List<String> children) {
    final used = rows(ClassificationKind.subcategory)
        .map((r) => r['name'].toString().trim().toLowerCase())
        .toSet();
    for (final child in children) {
      final text = child.trim();
      if (text.isEmpty) return 'Escribe el nombre de cada subcategoría';
      if (text.length > 80) return 'Máximo 80 caracteres por subcategoría';
      if (_reservedNames.contains(text.toLowerCase()))
        return 'Nombre reservado: $text';
      if (!used.add(text.toLowerCase()))
        return 'Subcategoría ya registrada: $text';
    }
    return null;
  }

  /// Guarda la categoría y sus nuevas subcategorías en una sola transacción.
  Future<bool> upsertCategoryTree(
    String name,
    List<String> children, {
    String? original,
  }) async {
    final next = name.trim();
    final additions = children.map((c) => c.trim()).toList();
    if (validateCategoryTree(next, additions, original: original) != null)
      return false;
    return commit(() {
      final issue = validateCategoryTree(next, additions, original: original);
      if (issue != null) throw StateError(issue);
      _applyUpsert(ClassificationKind.category, next, original: original);
      for (final child in additions) {
        _applyUpsert(ClassificationKind.subcategory, child, parent: next);
      }
    });
  }

  /// Renombrar no rompe los productos ni las subcategorías existentes.
  Future<bool> upsert(
    ClassificationKind kind,
    String name, {
    String? original,
    String? parent,
  }) async {
    if (kind == ClassificationKind.category)
      return upsertCategoryTree(name, const [], original: original);
    final next = name.trim();
    if (validate(kind, next, original: original, parent: parent) != null)
      return false;
    return commit(() {
      final error = validate(kind, next, original: original, parent: parent);
      if (error != null) throw StateError(error);
      _applyUpsert(kind, next, original: original, parent: parent);
    });
  }

  void _applyUpsert(
    ClassificationKind kind,
    String next, {
    String? original,
    String? parent,
  }) {
    if (original == null) {
      rows(kind).add({
        'name': next,
        if (kind == ClassificationKind.subcategory) 'parent': parent,
      });
      return;
    }
    final old = rows(kind).firstWhere((r) => r['name'] == original);
    if (original == 'Sin marca' &&
        kind == ClassificationKind.brand &&
        next != original)
      throw StateError('No se puede renombrar Sin marca');
    if (kind == ClassificationKind.category) {
      for (final sub in rows(ClassificationKind.subcategory)) {
        if (sub['parent'] == original) sub['parent'] = next;
      }
    }
    for (final p in shop.rows('products')) {
      if (p[kind.field] == original) {
        p[kind.field] = next;
        if (kind == ClassificationKind.subcategory) p['category'] = parent;
      }
    }
    old['name'] = next;
    if (kind == ClassificationKind.subcategory) old['parent'] = parent;
  }

  String? deletionIssue(ClassificationKind kind, Set<String> names) {
    if (kind == ClassificationKind.brand && names.contains('Sin marca'))
      return 'Sin marca es una opción reservada';
    if (kind == ClassificationKind.unit &&
        !rows(kind).any((r) => !names.contains(r['name'])))
      return 'Conserva al menos una unidad';
    if ((kind == ClassificationKind.unit || kind == ClassificationKind.brand) &&
        shop.rows('products').any((p) => names.contains(p[kind.field])))
      return 'Hay productos asociados. Cambia su clasificación primero.';
    return null;
  }

  /// Borra una selección mixta en una sola transacción. Nunca elimina productos
  /// ni movimientos; sólo desvincula las clasificaciones borradas.
  Future<bool> removeTreeSelection(
    Set<String> categories,
    Set<String> subcategories,
  ) {
    final parents = Set<String>.of(categories);
    final children = Set<String>.of(subcategories);
    return commit(() {
      final cascade = rows(ClassificationKind.subcategory)
          .where((r) => parents.contains(r['parent']))
          .map((r) => r['name'].toString())
          .toSet();
      for (final product in shop.rows('products')) {
        if (parents.contains(product['category']) ||
            cascade.contains(product['subcategory'])) {
          product['category'] = 'Sin categoría';
          product['subcategory'] = 'Sin subcategoría';
        } else if (children.contains(product['subcategory'])) {
          product['subcategory'] = 'Sin subcategoría';
        }
      }
      rows(ClassificationKind.subcategory).removeWhere(
        (r) => parents.contains(r['parent']) || children.contains(r['name']),
      );
      rows(ClassificationKind.category)
          .removeWhere((r) => parents.contains(r['name']));
    });
  }

  Future<bool> remove(ClassificationKind kind, Set<String> names) {
    if (kind == ClassificationKind.category)
      return removeTreeSelection(names, {});
    if (kind == ClassificationKind.subcategory)
      return removeTreeSelection({}, names);
    return commit(() {
      final issue = deletionIssue(kind, names);
      if (issue != null) throw StateError(issue);
      rows(kind).removeWhere((r) => names.contains(r['name']));
    });
  }
}
