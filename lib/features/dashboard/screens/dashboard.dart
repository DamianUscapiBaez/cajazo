// GUÍA DE MANTENIMIENTO: Interfaz del módulo dashboard. Solo lee registros; las tarjetas navegan con go().
// Cajazo | Indicadores y accesos rápidos del negocio.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

/// Indicadores y accesos rápidos del negocio.
mixin DashboardModule on WorkspaceState {
  @override
  Widget dashboard() {
    final sales = s.rows('sales').where((v) => v['voided'] != true).toList();
    final now = DateTime.now();
    final days = List.generate(
      7, (i) => DateTime(now.year, now.month, now.day - 6 + i));
    // Un solo recorrido: sirve igual con diez ventas o con diez mil.
    final byDay = <String, int>{};
    var receivable = 0, todayCount = 0;
    final today = date();
    for (final v in sales) {
      final at = '${v['at']}';
      final day = at.length >= 10 ? at.substring(0, 10) : at;
      byDay[day] = (byDay[day] ?? 0) + number(v['total']).round();
      if (day == today) todayCount++;
      receivable += number(v['balance']).round();
    }
    final amounts = [
      for (final d in days) byDay[d.toIso8601String().substring(0, 10)] ?? 0,
    ];
    final openBoxes = s.rows('sessions').where((r) => r['end'] == null).length;
    final pendingQuotes =
        s.rows('quotes').where((q) => q['status'] == 'Pendiente').length;
    final alerts = s.alerts.length;

    final quick = [
      for (final (label, icon, tone, open) in [
          ('Escanear', Icons.qr_code_scanner, IconTone.primary, () => scanAction()),
          ('Nuevo producto', Icons.add_box_outlined, IconTone.aqua, () => editProduct()),
          ('Recibir stock', Icons.move_to_inbox_outlined, IconTone.aqua, () => scanAction(receive: true)),
          (pendingQuotes == 0 ? 'Cotizaciones' : 'Cotizaciones · $pendingQuotes',
            Icons.request_quote_outlined, IconTone.violet, () => go(15)),
        ])
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: ToneIcon(icon, tone: tone, size: 36),
          title: Text(label, style: Theme.of(context).textTheme.titleSmall),
          onTap: () { open(); },
        ),
    ];

    return sheet('Resumen', [
      _hero(days, amounts, todayCount),
      tiles([
        StatCard(label: 'Caja', value: openBoxes == 0 ? 'Cerrada' : 'Abierta',
          detail: openBoxes == 0 ? 'Ábrela para cobrar' : plural(openBoxes, 'turno activo', 'turnos activos'),
          icon: Icons.wallet_outlined, tone: IconTone.aqua, onTap: () => go(8)),
        StatCard(label: 'Por cobrar', value: money(receivable),
          detail: 'Créditos pendientes', icon: Icons.account_balance_wallet_outlined,
          tone: IconTone.amber, onTap: () => go(16)),
        StatCard(label: 'Alertas de stock', value: '$alerts',
          detail: alerts == 0 ? 'Todo en orden' : 'Productos por revisar',
          icon: Icons.notifications_active_outlined,
          tone: alerts == 0 ? IconTone.violet : IconTone.danger, onTap: () => go(14)),
      ], max: 3),
      WideOr(
        wide: () => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: _recentSales(sales)),
          const SizedBox(width: 12),
          Expanded(child: Card(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Accesos rápidos', style: Theme.of(context).textTheme.titleLarge)),
              for (final tile in quick) tile,
              const SizedBox(height: AppSpace.sm),
            ]))),
        ]),
        narrow: () => stack([
          _recentSales(sales),
          section('Accesos rápidos'),
          tiles([for (final tile in quick) Card(child: tile)], min: 200),
        ]),
      ),
    ]);
  }

  /// Visor del día: cuánto se vendió, contra ayer, y la semana completa.
  Widget _hero(List<DateTime> days, List<int> amounts, int count) {
    final c = RegisterColors.of(context);
    final peak = amounts.fold<int>(1, (a, b) => a > b ? a : b);
    final diff = amounts.last - amounts[amounts.length - 2];
    final compare = diff == 0 ? 'igual que ayer'
        : '${money(diff.abs())} ${diff > 0 ? 'más' : 'menos'} que ayer';
    final headline = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Vendiste hoy', style: TextStyle(color: c.muted)),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: RunningMoney(amounts.last,
            style: displayType(46, color: c.onInk, height: 1.2))),
        Text('${plural(count, 'operación', 'operaciones')}, $compare',
          style: TextStyle(color: c.muted)),
        const SizedBox(height: 20),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240),
          child: ChargeButton(label: 'Nueva venta', onPressed: () => go(1))),
      ],
    );
    final week = SizedBox(
      height: 176,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < days.length; i++)
          Expanded(child: Tooltip(
            message: '${displayStamp(days[i].toIso8601String().substring(0, 10))}\n${money(amounts[i])}',
            child: Column(children: [
              // La barra ocupa una fracción real del espacio disponible.
              Expanded(child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: (amounts[i] / peak).clamp(.03, 1.0).toDouble(),
                  widthFactor: .6,
                  child: DecoratedBox(decoration: BoxDecoration(
                    color: i == days.length - 1 ? c.onInk : c.bar,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  ), child: const SizedBox.expand()),
                ),
              )),
              const SizedBox(height: AppSpace.sm),
              Text(i == days.length - 1 ? 'Hoy'
                  : const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'][days[i].weekday - 1],
                maxLines: 1,
                style: TextStyle(fontSize: 12, color: i == days.length - 1 ? c.onInk : c.muted)),
            ]),
          )),
      ]),
    );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: c.ink,
        borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: LayoutBuilder(builder: (_, box) => box.maxWidth >= 620
          ? Row(children: [
              Expanded(flex: 5, child: headline),
              const SizedBox(width: AppSpace.xl),
              Expanded(flex: 6, child: week),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              headline, const SizedBox(height: AppSpace.xl), week,
            ])),
    );
  }

  Widget _recentSales(List<Data> sales) {
    final theme = Theme.of(context);
    return Card(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Últimas ventas', style: theme.textTheme.titleLarge)),
            TextButton(onPressed: () => go(22), child: const Text('Ver todas')),
          ]),
        ),
        if (sales.isEmpty)
          const CajazoEmpty(icon: Icons.receipt_long_outlined,
            title: 'Aún no hay ventas', detail: 'Aquí aparecerá tu primer cobro.'),
        for (final v in sales.take(5))
          ListTile(
            title: Text('${v['customer']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(displayStamp(v['at'])),
            trailing: Text(money(number(v['total'])), style: displayType(16, height: 1.2)),
            onTap: () => go(22),
          ),
        const SizedBox(height: AppSpace.sm),
      ],
    ));
  }
}
