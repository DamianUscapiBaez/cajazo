// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// UI de fotografía del producto. La cámara y el estudio se reciben como servicios.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

class ProductPhoto extends StatelessWidget {
  final Data product;
  final ValueChanged<ImageSource> onPick;
  final VoidCallback onRemove, onEdit;
  const ProductPhoto({
    super.key,
    required this.product,
    required this.onPick,
    required this.onRemove,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    final hasImage = (product['image'] ?? '') != '';
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => onPick(ImageSource.gallery),
          child: photo(product, size: 144),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => onPick(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Cámara'),
            ),
            TextButton.icon(
              onPressed: () => onPick(ImageSource.gallery),
              icon: const Icon(Icons.image_outlined),
              label: const Text('Galería'),
            ),
            if (hasImage) ...[
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.crop_rotate),
                label: const Text('Editar'),
              ),
              IconButton(
                tooltip: 'Quitar imagen',
                onPressed: onRemove,
                icon: Icon(Icons.delete_outline, color: scheme.error),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
