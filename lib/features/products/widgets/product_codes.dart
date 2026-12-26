// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Código principal y códigos alternativos. Los chips representan códigos reales.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';

class ProductCodes extends StatelessWidget {
  final Data product;
  final bool editing;
  final ValueChanged<String> onSku, onBarcode;
  final VoidCallback onScan, onGenerate, onAdd;
  final VoidCallback? onLink;
  final ValueChanged<String> onRemove;
  final int revision;
  const ProductCodes({
    super.key,
    required this.product,
    required this.editing,
    required this.onSku,
    required this.onBarcode,
    required this.onScan,
    required this.onGenerate,
    required this.onAdd,
    this.onLink,
    required this.onRemove,
    required this.revision,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: TextFormField(
              key: ValueKey(revision),
              initialValue: (product['barcode'] ?? '').toString(),
              onChanged: onBarcode,
              decoration: cleanInputDecoration(
                context,
                hint: 'Código de barras (opcional)',
              ).copyWith(prefixIcon: const Icon(Icons.qr_code_2)),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primaryFixed,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryFixed),
            onPressed: onScan,
            tooltip: 'Escanear',
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: onGenerate,
            icon: const Icon(Icons.qr_code_2),
            label: const Text('Generar código'),
          ),
          if (onLink != null) TextButton.icon(
            onPressed: onLink, icon: const Icon(Icons.link), label: const Text('Vincular producto'),
          ),
        ],
      ),
      if (extraCodes(product).isNotEmpty)
        const Text('Códigos anteriores (conservados por compatibilidad)'),
      for (final code in extraCodes(product))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.qr_code_2),
          title: Text(code),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => onRemove(code),
          ),
        ),
    ],
  );
}
