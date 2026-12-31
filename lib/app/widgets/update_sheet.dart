import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/sync/app_update.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

/// Avisa que hay una versión nueva. Siempre se puede dejar para después.
Future<void> showUpdateSheet(BuildContext context, AppUpdate update) =>
    adaptiveModal<void>(context, Builder(builder: (ctx) {
      final theme = Theme.of(ctx);
      return SingleChildScrollView(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const ToneIcon(Icons.system_update_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text('Hay una versión nueva', style: theme.textTheme.titleLarge)),
          ]),
          const SizedBox(height: 16),
          if (update.notes.isNotEmpty) ...[
            Text(update.notes, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 12),
          ],
          Text('$appName ${update.version}. Tus datos no se pierden al actualizar.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52),
              textStyle: displayType(17, height: 1.2)),
            onPressed: () async {
              final opened = await openUpdate(update);
              if (!ctx.mounted) return;
              opened ? Navigator.pop(ctx) : showNotice(ctx, 'No se pudo abrir el enlace.');
            },
            child: const Text('Actualizar')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Después')),
        ]));
    }));
