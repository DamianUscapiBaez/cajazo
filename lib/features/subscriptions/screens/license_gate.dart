// Primera entrada: abre la licencia del equipo y deja que Cajito dé la bienvenida.
// No usa Internet; Runia registra la prueba después.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:runia/runia.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/tutorial/screens/tutorial_screen.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

/// Cajito sale una vez por negocio, y nunca a quien ya venía trabajando.
bool needsTutorial(Shop shop) => shop.data['tutorialSeen'] != true &&
    shop.rows('sales').isEmpty && shop.rows('products').isEmpty;

class LicenseGate extends StatefulWidget {
  final Shop shop;
  final LicenseService service;
  final Widget Function() builder;
  const LicenseGate({super.key, required this.shop, required this.service, required this.builder});
  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> {
  bool ready = false;
  late bool tutorial = needsTutorial(widget.shop);

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    await widget.service.open(widget.shop);
    if (mounted) setState(() => ready = true);
  }

  Future<void> _finish() async {
    setState(() => tutorial = false);
    try {
      await widget.shop.commit(() => widget.shop.data['tutorialSeen'] = true);
    } catch (e) {
      debugPrint('Tutorial: $e'); // Volverá a salir la próxima vez.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Scaffold(body: Center(child: CajazoMark(size: 72)));
    if (!tutorial) return widget.builder();
    final license = widget.service.license;
    return TutorialScreen(onDone: _finish,
      trialDays: license.status == RuniaStatus.trial ? license.daysLeft : null);
  }
}
