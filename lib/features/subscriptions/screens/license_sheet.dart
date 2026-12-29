import 'package:pos_pro/app/app_features.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:runia/runia.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart' show playRelease;
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajito.dart';

String _days(RuniaLicense l) => switch (l.daysLeft) {
  null => 'No vence',
  1 => 'Termina hoy',
  final n => 'Te quedan ${plural(n, 'día')}',
};

/// Título y explicación de cada situación.
(String, String) licenseText(LicenseService service, Shop shop) {
  final l = service.license;
  if (service.isFree(shop) && (l.status != RuniaStatus.none || service.needsKey)) {
    return (switch (l.status) {
      RuniaStatus.expired => l.trial ? 'Tu prueba terminó' : 'Tu plan venció',
      RuniaStatus.blocked => 'Tu licencia está desactivada',
      RuniaStatus.offline => 'Conéctate a Internet',
      _ => 'Modo gratis',
    }, '${l.status == RuniaStatus.offline ? 'Pasaron muchos días sin conexión. Mientras tanto, sigues en modo gratis. '
        : 'Sigues en modo gratis. '}Hoy llevas ${salesOn(shop, date())} de $freeSales ventas y tienes '
      '${activeProducts(shop)} de $freeProducts productos. Activa tu plan para quitar los límites.');
  }
  return switch (l.status) {
    RuniaStatus.trial => ('Prueba gratis', '${_days(l)}.${service.registered ? ''
        : service.problem == null || service.problem!.isOffline ? ' Se registra sola cuando haya Internet.'
        : ' Todavía no se pudo registrar: ${service.problem!.message}'}'),
    RuniaStatus.active => (service.currentPlan == null ? 'Plan activo' : planTitle(service.currentPlan!), l.expiresAt == null ? 'No vence.'
        : '${_days(l)}. Vence el ${displayStamp(l.expiresAt!.toIso8601String().substring(0, 10))}.'),
    // Las demás siempre están en modo gratis y ya se explicaron arriba.
    RuniaStatus.expired || RuniaStatus.offline || RuniaStatus.blocked => ('Modo gratis', ''),
    RuniaStatus.none when service.problem != null && !service.problem!.isOffline =>
      (service.needsKey ? 'Activa tu plan' : 'Tu prueba gratis no empezó', service.problem!.message),
    RuniaStatus.none => ('Empieza tu prueba gratis',
      'Conéctate a Internet una vez para empezarla.'),
  };
}

/// «Plan Mensual», aunque en el panel ya se haya escrito con «Plan».
String planTitle(RuniaPlan p) =>
    p.name.toLowerCase().startsWith('plan') ? p.name : 'Plan ${p.name}';

/// «S/ 20.00 al mes».
String planPrice(RuniaPlan p) {
  final amount = p.currency == 'PEN' ? money(p.price)
      : '${p.currency} ${(p.price / 100).toStringAsFixed(2)}';
  return '$amount ${switch (p.cycle) { 'monthly' => 'al mes', 'yearly' => 'al año', _ => 'pago único' }}';
}

/// Falso si la venta no puede seguir. Explica por qué y permite activar.
Future<bool> allowSale(BuildContext context, Shop shop) async {
  final service = LicenseService.instance;
  if (service.canSell(shop)) return true;
  await showLicense(context, shop);
  return service.canSell(shop);
}

/// Falso si ya no caben más productos en el modo gratis.
Future<bool> allowProduct(BuildContext context, Shop shop, {bool import = false}) async {
  final service = LicenseService.instance;
  bool allowed() => import ? service.canImport(shop) : service.canAddProduct(shop);
  if (allowed()) return true;
  await showLicense(context, shop);
  return allowed();
}

Future<void> showLicense(BuildContext context, Shop shop) =>
    adaptiveModal<void>(context, _LicenseSheet(shop: shop));

class _LicenseSheet extends StatefulWidget {
  final Shop shop;
  const _LicenseSheet({required this.shop});
  @override
  State<_LicenseSheet> createState() => _LicenseSheetState();
}

class _LicenseSheetState extends State<_LicenseSheet> {
  final service = LicenseService.instance;
  final key = TextEditingController();
  bool busy = false, typing = false;
  String? error;
  RuniaPlan? chosen;

  @override
  void initState() {
    super.initState();
    if (!playRelease) unawaited(service.loadPlans());
  }

  @override
  void dispose() {
    key.dispose();
    super.dispose();
  }

  Future<void> run(Future<String?> Function() task, String done) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() { busy = true; error = null; });
    final reason = await task();
    if (!mounted) return;
    setState(() { busy = false; error = reason; });
    if (reason == null && service.license.canOperate) {
      showNotice(context, done, tone: NoticeTone.success);
      Navigator.pop(context);
    }
  }

  Future<void> contact() async {
    final text = Uri.encodeComponent('Hola, quiero ${chosen == null ? 'activar $appName'
        : 'el ${planTitle(chosen!)} de $appName (${planPrice(chosen!)})'} para '
        '${widget.shop.data['company']?['name'] ?? 'mi negocio'}.');
    final opened = await launchUrl(Uri.parse('https://wa.me/$supportWhatsapp?text=$text'),
      mode: LaunchMode.externalApplication);
    if (!opened && mounted) showNotice(context, 'No se pudo abrir WhatsApp.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: service, builder: (context, _) {
    final theme = Theme.of(context);
    final l = service.license;
    final (title, detail) = licenseText(service, widget.shop);
    return SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _LicenseBanner(title: title, detail: l.status == RuniaStatus.trial ? null : detail, license: l),
      if (l.status == RuniaStatus.trial && !service.registered) Padding(padding: const EdgeInsets.only(top: 12),
        child: Text(service.problem == null || service.problem!.isOffline
            ? 'Se registra sola cuando haya Internet.' : 'Todavía no se pudo registrar: ${service.problem!.message}',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
      if (l.devices > 0 && l.status != RuniaStatus.trial) Padding(padding: const EdgeInsets.only(top: 4),
        child: Text('Hasta ${plural(l.devices, 'equipo')}.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
      // Google Play no permite activar compras hechas fuera de la tienda.
      if (!playRelease) ...[
        if (service.plans case final plans? when plans.isNotEmpty) ...[
          const SizedBox(height: 20),
          PlanOptions(plans: plans, current: service.currentPlan?.code, chosen: chosen?.code,
            onChoose: supportWhatsapp.isEmpty || busy ? null : (p) => setState(() => chosen = p)),
        ],
        const SizedBox(height: 20),
        // Durante la prueba casi nadie tiene una clave: el campo no estorba.
        if (!typing && l.canOperate) OutlinedButton(onPressed: () => setState(() => typing = true),
          child: const Text('Ya tengo una clave'))
        else ...[
        TextField(controller: key, autofocus: typing, enabled: !busy, autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() => error = null),
          onSubmitted: (_) => run(() => service.activate(key.text, widget.shop), 'Tu plan está activo'),
          decoration: InputDecoration(labelText: 'Clave de activación',
            hintText: 'CAJA-XXXX-XXXX-XXXX', errorText: error, errorMaxLines: 3)),
        const SizedBox(height: 16),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52),
            textStyle: displayType(17, height: 1.2)),
          onPressed: busy || key.text.trim().isEmpty ? null
              : () => run(() => service.activate(key.text, widget.shop), 'Tu plan está activo'),
          child: Text(busy ? 'Comprobando…' : 'Activar')),
        ],
        if (supportWhatsapp.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: busy ? null : contact,
            icon: const Icon(Icons.chat_outlined), label: Text(chosen == null ? 'Pedir mi clave por WhatsApp'
              : 'Pedir ${planTitle(chosen!)}')),
        ],
      ] else if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
        child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
      const SizedBox(height: 4),
      TextButton(onPressed: busy ? null : () => run(() async {
        return service.refresh(widget.shop, (change) async {
          await widget.shop.commit(change);
          return true;
        });
      }, 'Licencia actualizada'), child: const Text('Volver a comprobar')),
    ]));
  });
}

/// Estado de la licencia con los colores de Cajazo.
class _LicenseBanner extends StatelessWidget {
  final String title;
  final String? detail;
  final RuniaLicense license;
  const _LicenseBanner({required this.title, required this.detail, required this.license});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, ink = cs.onPrimaryFixed;
    final days = license.status == RuniaStatus.trial ? license.daysLeft : null;
    return Container(padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      decoration: BoxDecoration(color: cs.primaryFixed, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: displayType(days == null ? 24 : 18, color: ink, height: 1.15)),
            const SizedBox(height: 4),
            if (days != null) Text(days == 1 ? 'Termina hoy' : 'Te quedan $days días',
              style: displayType(28, color: ink, height: 1.1))
            else if (detail != null) Text(detail!, style: TextStyle(fontSize: 16, height: 1.4, color: ink)),
          ])),
          const SizedBox(width: 12),
          Cajito(width: 64, mood: license.canOperate ? CajitoMood.happy : CajitoMood.hello),
        ]),
        if (days != null) Padding(padding: const EdgeInsets.only(top: 16), child: ExcludeSemantics(
          child: LinearProgressIndicator(value: (days / trialDays).clamp(0.0, 1.0), minHeight: 8,
            borderRadius: BorderRadius.circular(4), color: ink, backgroundColor: Colors.white))),
      ]));
  }
}

/// Los planes publicados en Runia. Sin [onChoose] solo se muestran.
class PlanOptions extends StatelessWidget {
  final List<RuniaPlan> plans;
  final String? current, chosen;
  final ValueChanged<RuniaPlan>? onChoose;
  const PlanOptions({super.key, required this.plans, this.current, this.chosen, this.onChoose});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Elige tu plan', style: theme.textTheme.titleLarge),
      for (final plan in plans) Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(
        button: onChoose != null, selected: plan.code == chosen,
        child: Material(
          color: plan.code == chosen ? scheme.primaryContainer : scheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: plan.code == chosen ? scheme.primary : scheme.outlineVariant)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onChoose == null ? null : () => onChoose!(plan),
            child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(planTitle(plan), style: theme.textTheme.titleMedium)),
                if (plan.code == current) const StatusPill('Tu plan', tone: StatusTone.success)
                else if (plan.code == chosen) Icon(Icons.check_circle, size: 22, color: scheme.primary),
              ]),
              const SizedBox(height: 4),
              Text(planPrice(plan), style: displayType(24, color: scheme.onSurface, height: 1.2)),
              if (plan.cycle == 'yearly' && plan.currency == 'PEN')
                Text('Equivale a ${money((plan.price / 12).round())} al mes',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 10),
              for (final item in ['Ventas y productos sin límite', plural(plan.devices, 'equipo'), ...plan.features])
                Padding(padding: const EdgeInsets.only(top: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.check, size: 20, color: scheme.primary), const SizedBox(width: 8),
                  Expanded(child: Text(item, style: theme.textTheme.bodyMedium)),
                ])),
            ]))),
        ))),
    ]);
  }
}
