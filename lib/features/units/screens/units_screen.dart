// GUÍA DE MANTENIMIENTO: Interfaz del módulo units. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/features/classification/screens/classification_screen.dart';

class UnitsScreen extends StatelessWidget {
  final ClassificationRepository repo;
  const UnitsScreen({super.key, required this.repo});
  @override
  Widget build(BuildContext context) => ClassificationScreen(
    repo: repo,
    kind: ClassificationKind.unit,
    icon: Icons.straighten,
  );
}
