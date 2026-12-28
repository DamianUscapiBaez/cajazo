// Bienvenida a la prueba gratis: una sola vez, al terminar los datos del negocio.
// No usa Internet; Runia registra la prueba después.
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

class LicenseGate extends StatefulWidget {
  final Shop shop;
  final LicenseService service;
  final Widget Function() builder;
  const LicenseGate({super.key, required this.shop, required this.service, required this.builder});
  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> {
  /// Nulo mientras se lee la licencia del equipo.
  bool? welcome;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final started = await widget.service.open(widget.shop);
    // A quien ya venía usando Cajazo no se le interrumpe.
    final used = widget.shop.rows('sales').isNotEmpty || widget.shop.rows('products').isNotEmpty;
    if (mounted) setState(() => welcome = started && !used);
  }

  @override
  Widget build(BuildContext context) {
    if (welcome == false) return widget.builder();
    if (welcome == null) return const Scaffold(body: Center(child: CajazoMark(size: 72)));
    final theme = Theme.of(context), cs = theme.colorScheme;
    return Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Align(alignment: Alignment.centerLeft, child: CajazoMark(size: 76)),
          const SizedBox(height: 20),
          Text('Tu prueba gratis empezó', style: displayType(30, color: cs.onSurface, height: 1.1)),
          const SizedBox(height: 10),
          Text('Tienes $trialDays días para usar Cajazo completo, también sin Internet. No pagas nada ahora.'
            '${widget.shop.workspace == 'local' ? ' Después puedes seguir gratis con $freeSales ventas al día.' : ''}',
            style: theme.textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 28),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56),
              textStyle: displayType(18, height: 1.2)),
            onPressed: () => setState(() => welcome = false), child: const Text('Empezar')),
        ]))))));
  }
}
