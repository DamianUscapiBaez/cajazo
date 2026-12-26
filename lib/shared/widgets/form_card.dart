// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
import 'package:flutter/material.dart';

import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

/// Sección plana compartida para formularios.
class FormCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final bool contained;
  const FormCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.contained = false,
  });
  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ToneIcon(icon, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        child,
        if (!contained) ...[const SizedBox(height: 12), const Divider()],
      ],
    );
    if (contained) return Card(child: Padding(padding: const EdgeInsets.all(18), child: content));
    return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: content);
  }
}

class FormGrid extends StatelessWidget {
  final List<Widget> children;
  const FormGrid({super.key, required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final width = box.maxWidth >= 640
          ? (box.maxWidth - 16) / 2
          : box.maxWidth;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final widget in children) SizedBox(width: width, child: widget),
        ],
      );
    },
  );
}
