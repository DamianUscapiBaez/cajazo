import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

import '../models/plan.dart';
import '../repositories/plan_usage_repository.dart';

/// La pantalla presenta las opciones comerciales sin conceder derechos de
/// pago en el cliente. La base de datos actual sigue siendo la autoridad local.
class PlansScreen extends StatefulWidget {
  final PlanUsageRepository repository;
  const PlansScreen({super.key, required this.repository});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final usage = widget.repository.read();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Planes y dispositivos'),
        actions: [
          IconButton(
            tooltip: 'Actualizar uso',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              const ToneIcon(Icons.phonelink_lock_outlined),
                              const SizedBox(width: 12),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Modo local', style: theme.textTheme.titleLarge),
                                  const Text('Datos en este dispositivo'),
                                ],
                              )),
                            ]),
                            const SizedBox(height: 16),
                            const Text('Tu negocio funciona sin internet. Los demás dispositivos no comparten esta base de datos.'),
                            const SizedBox(height: 8),
                            Text('Licencia comercial aún no conectada.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                            const Divider(height: 28),
                            Text('Uso registrado en este equipo', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 12),
                            _Usage(label: 'Ventas de hoy', count: usage.salesToday),
                            const SizedBox(height: 10),
                            _Usage(label: 'Productos activos', count: usage.activeProducts),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('Opciones de plan', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text('Precios referenciales. La activación se habilitará al conectar Runia.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 16),
                    LayoutBuilder(builder: (context, bounds) {
                      final width = bounds.maxWidth >= 640
                          ? (bounds.maxWidth - 16) / 2 : bounds.maxWidth;
                      return Wrap(spacing: 16, runSpacing: 16, children: [
                        for (final plan in plans)
                          SizedBox(width: width, child: _PlanCard(plan: plan)),
                      ]);
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Usage extends StatelessWidget {
  final String label;
  final int count;
  const _Usage({required this.label, required this.count});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      Text('$count', style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}

class _PlanCard extends StatelessWidget {
  final PlanDefinition plan;
  const _PlanCard({required this.plan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final features = [
      plan.dailySales == null ? 'Ventas sin límite comercial'
          : '${plan.dailySales} ventas por día',
      plan.products == null ? 'Productos sin límite comercial'
          : 'Hasta ${plan.products} productos activos',
      if (plan.devices == 1) 'Un solo dispositivo' else 'Varios dispositivos (previsto)',
      if (plan.cloud) ...[
        'Sincronización y respaldo en nube (previstos)',
        if (AppFeatures.webCatalog) 'Catálogo web completo (previsto)',
      ] else ...[
        'Datos locales y copia manual',
        if (AppFeatures.webCatalog)
          plan.dailyWebOrders == 0 ? 'Sin pedidos web en este plan'
          : '${plan.dailyWebOrders} pedidos web por día (previsto)',
      ],
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(plan.cloud ? Icons.cloud_outlined : Icons.phone_android,
                color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(plan.name, style: theme.textTheme.titleLarge)),
            ]),
            const SizedBox(height: 16),
            Text('S/ ${(plan.priceInCents / 100).toStringAsFixed(0)}',
              style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text(plan.billing, style: theme.textTheme.bodySmall),
            const Divider(height: 28),
            for (final feature in features)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.check_circle_outline, size: 19, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(feature)),
                ]),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AppDialog(
                  title: plan.name,
                  icon: Icons.info_outline,
                  message: 'La activación requiere una licencia verificada por Runia. No se realizará ningún cobro ni se cambiará tu acceso actual.',
                  primary: FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido')),
                ),
              ),
              child: const Text('Ver disponibilidad'),
            ),
          ],
        ),
      ),
    );
  }
}
