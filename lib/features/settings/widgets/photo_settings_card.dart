import 'package:flutter/material.dart';

import 'package:pos_pro/shared/components.dart';

class PhotoSettingsCard extends StatelessWidget {
  final bool multiple;
  final ValueChanged<bool> onMultipleChanged;
  final VoidCallback onOpenStudio;
  const PhotoSettingsCard({
    super.key,
    required this.multiple,
    required this.onMultipleChanged,
    required this.onOpenStudio,
  });
  @override
  Widget build(BuildContext context) => panel([
    section('Gestión de imágenes'),
    const Text('Compresión automática · sin internet'),
    SwitchListTile(
      value: multiple,
      onChanged: onMultipleChanged,
      title: const Text('Varias fotos por producto'),
      subtitle: const Text(
        'Hasta 4 fotos adicionales. Desactivar no elimina las fotos.',
      ),
    ),
    OutlinedButton.icon(
      onPressed: onOpenStudio,
      icon: const Icon(Icons.photo_outlined),
      label: const Text('Gestionar fotografías'),
    ),
  ]);
}
