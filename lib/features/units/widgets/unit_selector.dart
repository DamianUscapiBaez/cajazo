// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/features/classification/widgets/category_selector.dart';

class UnitSelector extends StatelessWidget {
  final ClassificationRepository repo;
  final String value;
  final ValueChanged<String> onChanged;
  const UnitSelector({
    super.key,
    required this.repo,
    required this.value,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => CategorySelector(
    repo: repo,
    kind: ClassificationKind.unit,
    value: value,
    onChanged: onChanged,
  );
}
