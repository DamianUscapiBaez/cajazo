// GUÍA DE MANTENIMIENTO: Interfaz del módulo brands. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Aquí se personaliza la vista de marcas y sus acciones.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/features/classification/screens/classification_screen.dart';

class BrandsScreen extends StatelessWidget {
  final ClassificationRepository repo;
  const BrandsScreen({super.key, required this.repo});
  @override
  Widget build(BuildContext context) => ClassificationScreen(
    repo: repo,
    kind: ClassificationKind.brand,
    icon: Icons.sell_outlined,
  );
}
