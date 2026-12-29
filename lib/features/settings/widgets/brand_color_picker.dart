import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

/// Selector de identidad visual. Los contrastes los calcula ColorScheme.
class BrandColorPicker extends StatelessWidget {
  final String selected;
  const BrandColorPicker({super.key, required this.selected});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Personaliza $appName',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Elige el color de las acciones y selecciones de tu negocio.',
          ),
          const SizedBox(height: 12),
          for (final entry in brandColors.entries)
            ListTile(
              leading: CircleAvatar(backgroundColor: entry.value),
              title: Text(entry.key),
              trailing: selected == entry.key
                  ? const Icon(Icons.check_circle)
                  : null,
              onTap: () => Navigator.pop(context, entry.key),
            ),
        ],
      ),
    ),
  );
}
