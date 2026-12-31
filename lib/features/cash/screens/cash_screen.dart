// Cuadre completo: al abrir el módulo se muestra directamente el turno.
// Abrir desde una venta utiliza exactamente el mismo formulario.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

import '../repositories/cash_repository.dart';
import '../widgets/cash_movement_modal.dart';
import '../widgets/cash_opening_modal.dart';
import '../widgets/cash_widgets.dart';
import 'cash_history_screen.dart';
import 'cash_report_screen.dart';

class CashScreen extends StatefulWidget {
  final CashRepository repo;
  final Future<bool> Function(void Function()) onSave;
  final String? initialBox;
  final bool returnAfterOpen, embedded;
  const CashScreen({super.key, required this.repo, required this.onSave,
    this.initialBox, this.returnAfterOpen = false, this.embedded = false});

  @override
  State<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends State<CashScreen> {
  CashRepository get repo => widget.repo;
  String? selected;
  Data? get session => selected == null ? null : repo.shop.session(selected!);
  final scroll = ScrollController();
  final cash = TextEditingController();
  final remaining = TextEditingController(text: '0.00');
  final note = TextEditingController();
  final digital = <String, TextEditingController>{};
  bool showDigital = false, busy = false, showUnusedDigital = false;
  // Hasta que el usuario indique otro importe, conserva todo el sencillo.
  bool remainingEdited = false;
  bool get opened => session != null;

  @override
  void initState() {
    super.initState();
    selected = widget.initialBox ?? repo.boxes.where((b) => repo.shop.session(b) != null).firstOrNull
        ?? repo.boxes.firstOrNull;
    if (!repo.boxes.contains(selected)) selected = repo.boxes.firstOrNull;
    _resetDraft();
  }

  String decimal(int amount) => (amount / 100).toStringAsFixed(2);

  void _resetDraft() {
    cash.clear();
    remaining.text = '0.00';
    remainingEdited = false;
    note.clear();
    for (final c in digital.values) { c.clear(); }
    showDigital = false;
    showUnusedDigital = false;
  }

  TextEditingController fieldFor(String method) =>
      digital.putIfAbsent(method, () => TextEditingController());

  @override
  void dispose() {
    scroll.dispose();
    cash.dispose();
    remaining.dispose();
    note.dispose();
    for (final c in digital.values) { c.dispose(); }
    super.dispose();
  }

  void resetTurnView() {
    setState(_resetDraft);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void changed() => setState(() {});
  void countChanged() => setState(() {
    final counted = cashInput(cash.text);
    if (!remainingEdited && counted != null) {
      remaining.text = decimal(counted);
    }
  });
  void message(String text) => showNotice(context, text);

  Future<bool> _save(void Function() change) async {
    if (busy) return false;
    setState(() => busy = true);
    try {
      final success = await widget.onSave(change);
      if (!success && mounted) message('No se guardó el cambio. Intenta de nuevo.');
      return success;
    } catch (_) {
      if (mounted) message('No se pudo guardar la operación.');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<String,int>? _digitalValues(Data? current) {
    final result = <String,int>{};
    for(final m in repo.digitalMethods(current)) {
      final v = fieldFor(m).text.trim();
      if (v.isEmpty) continue;
      final n = cashInput(v);
      if (n == null || (current == null && n > maxMoney)) return null;
      result[m] = n;
    }
    return result;
  }

  Future<void> open() async {
    final amount = cashInput(cash.text);
    final balances = _digitalValues(null);
    if (selected == null || amount == null || balances == null ||
        amount > repo.openingLimit(selected!)) {
      message('Revisa los saldos de apertura.');
      return;
    }
    final box = selected!;
    final openingNote = note.text;
    FocusScope.of(context).unfocus();
    final confirmed = await adaptiveModal<bool>(context, Builder(builder: (ctx) =>
      SingleChildScrollView(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Confirmar apertura', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 16),
          CashLine('Efectivo inicial', money(amount), strong: true),
          for (final entry in balances.entries) CashLine(entry.key, money(entry.value)),
          const SizedBox(height: 12),
          const Text('Confirma el fondo real con el que inicias el turno.'),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar apertura')),
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        ]))));
    if (!mounted || confirmed != true || selected != box || session != null) return;
    if (await _save(() => repo.open(box, amount, balances, openingNote)) && mounted) {
      if (widget.returnAfterOpen) {
        Navigator.pop(context);
        return;
      }
      resetTurnView();
      message('Caja abierta correctamente');
    }
  }

  Future<void> adjustOpening({bool cancel = false}) async {
    final current = session;
    final box = selected;
    if (busy || current == null || box == null) return;
    final result = await cashOpeningModal(context, repo, current, cancel: cancel);
    if (!mounted || result == null) return;
    if (await _save(() {
      if (cancel) {
        repo.cancelOpening(box, current, result['reason'] as String);
      } else {
        repo.correctOpening(box, current, result['cash'] as int,
          Map<String, int>.from(result['digital'] as Map), result['reason'] as String);
      }
    }) && mounted) {
      resetTurnView();
      message(cancel ? 'Apertura anulada' : 'Apertura corregida');
    }
  }

  Future<void> movement(String type) async {
    final current = session;
    final box = selected;
    if (current == null || box == null || busy) return;
    final data = await cashMovementModal(context, repo, current, type);
    if (data == null || !mounted) return;
    if (await _save(() => repo.move(box, current, type, data['method'] as String,
      data['amount'] as int, data['note'] as String)) && mounted) {
      message('Se registró el movimiento');
    }
  }

  Future<void> close() async {
    final current = session;
    final box = selected;
    final counted = cashInput(cash.text);
    final left = cashInput(remaining.text);
    final balances = _digitalValues(current);
    if (current == null || box == null || counted == null || left == null ||
        balances == null || left > counted) {
      message('Completa el conteo y revisa el dinero para el próximo turno.');
      return;
    }
    FocusScope.of(context).unfocus();
    final diff = counted - number(current['cash']).round();
    final ok = await adaptiveModal<bool>(context, Builder(builder: (ctx) =>
      SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Confirmar cierre', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 16),
          CashLine('Efectivo contado', money(counted)),
          CashLine('Diferencia de caja', money(diff)),
          CashLine('Dinero para el próximo turno', money(left)),
          CashLine('Dinero que retiras al cierre', money(counted - left), strong: true),
          const SizedBox(height: 16),
          const Text('El turno se guardará en el historial. Ya no se podrán agregar ventas a este turno.'),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar cierre')),
          TextButton(onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        ]),
      ),
    ));
    if (!mounted || ok != true) return;
    if (await _save(() => repo.close(box, current, counted, balances, left, note.text)) && mounted) {
      final closed = repo.history(box: box).firstWhere((v) => repo.sameSession(v, current));
      resetTurnView();
      showNotice(context, 'Cierre guardado en el historial',
        action: SnackBarAction(label: 'Ver reporte', onPressed: () {
          if (mounted) {
            Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => CashReportScreen(data: repo.summary(closed))));
          }
        }));
    }
  }

  /// Un borrador del cuadre puede previsualizarse sin cerrar ni registrar nada.
  Data draftReport() {
    final current = session!;
    final result = repo.summary(current);
    final counted = cashInput(cash.text);
    final left = cashInput(remaining.text);
    final balances = _digitalValues(current) ?? <String,int>{};
    return {...result,
      if(counted != null) 'count': counted,
      if(counted != null) 'difference': counted - number(current['cash']).round(),
      if(counted != null && left != null && left <= counted) 'remainingCash': left,
      if(counted != null && left != null && left <= counted) 'closingWithdrawal': counted - left,
      'countMethods': {if(counted != null) 'Efectivo': counted, ...balances},
      'closingNote': note.text.trim(),
    };
  }

  Future<void> report({bool print = false}) async {
    if (session == null || busy) return;
    if (print && !AppFeatures.pdfAvailable) { message(AppFeatures.pdfUnavailable); return; }
    if (_digitalValues(session) == null) {
      message('Revisa los saldos digitales antes de generar el reporte.');
      return;
    }
    final data = draftReport();
    if (print) {
      try { await printCashReport(data); } catch (_) {
        if (mounted) message('No se pudo abrir la impresión.');
      }
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => CashReportScreen(data: data)));
    }
  }

  Future<void> history() async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => CashHistoryScreen(repo: repo)));
  }

  Widget _boxPicker() {
    final options = repo.boxes;
    if (options.length == 1 || widget.returnAfterOpen) {
      final c = Theme.of(context).colorScheme;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(children: [
          Icon(Icons.point_of_sale_outlined, color: c.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(repo.boxes.length == 1
            ? 'Caja de ${repo.shop.data['company']['name'] ?? 'Mi negocio'}'
            : selected ?? 'Sin caja', style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
    }
    return DropdownButtonFormField<String>(
      key: ValueKey(selected),
      initialValue: options.contains(selected) ? selected : null, isExpanded: true,
      decoration: const InputDecoration(labelText: 'Caja de trabajo',
        prefixIcon: Icon(Icons.point_of_sale_outlined)),
      items: [for (final b in options) DropdownMenuItem(value: b, child: Text(b, overflow: TextOverflow.ellipsis))],
      onChanged: busy || widget.returnAfterOpen ? null : (name) {
        if (name == null) return;
        setState(() { selected = name; _resetDraft(); });
      },
    );
  }

  Widget _historyTile() {
    final count = repo.history().length;
    return Card(
      child: ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: const ToneIcon(Icons.history_rounded),
        title: const Text('Historial de cajas'),
        subtitle: Text(count == 0 ? 'Aún no hay cierres' : '$count turnos cerrados'),
        trailing: const Icon(Icons.chevron_right),
        onTap: busy ? null : history));
  }

  Widget _opening() {
    final list = repo.digitalMethods();
    return CashCard(title: 'Abrir caja', icon: Icons.lock_open_rounded,
      subtitle: 'Registra el dinero con el que empiezas el turno.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _boxPicker(),
        const SizedBox(height: 14),
        CashMoneyField(controller: cash, label: 'Efectivo inicial', enabled: !busy,
          max: selected == null ? maxMoney : repo.openingLimit(selected!), onChanged: changed),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ActionChip(label: const Text('Sin efectivo · S/ 0.00'),
            onPressed: busy ? null : () => setState(() => cash.text = '0.00')),
          if (selected != null && repo.suggestedOpening(selected!) > 0)
            ActionChip(label: Text('Usar saldo anterior · ${money(repo.suggestedOpening(selected!))}'),
              onPressed: busy ? null : () => setState(() => cash.text = decimal(repo.suggestedOpening(selected!)))),
        ]),
        if (list.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(
            icon: Icon(showDigital ? Icons.expand_less : Icons.add),
            label: Text(showDigital ? 'Ocultar saldos iniciales' : 'Saldo en otros métodos (opcional)'),
            onPressed: busy ? null : () => setState(() => showDigital = !showDigital),
          )),
          if (!showDigital && digital.values.any((c) => c.text.trim().isNotEmpty))
            const Text('Se conservarán los saldos que ingresaste. Vuelve a expandir para editarlos.'),
          if (showDigital) for (final m in list) ...[
            const SizedBox(height: 12),
            CashMoneyField(controller: fieldFor(m), label: 'Saldo inicial de $m', max: maxMoney,
              enabled: !busy, onChanged: changed),
          ],
        ],
        const SizedBox(height: 6),
        ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('Nota de apertura (opcional)'),
          children: [TextField(controller: note, maxLines: 2, enabled: !busy,
            decoration: const InputDecoration(hintText: 'Escribe una nota'))]),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: busy || selected == null || cashInput(cash.text) == null ||
            cashInput(cash.text)! > repo.openingLimit(selected!) ||
            _digitalValues(null) == null ? null : open,
          icon: const Icon(Icons.lock_open_rounded), label: const Text('Abrir caja')),
      ]),
    );
  }

  Widget _summary(Data v) {
    final c = RegisterColors.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Efectivo esperado en caja', style: TextStyle(color: c.muted)),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(cashValue(v, 'cash'), style: displayType(42, color: c.onInk, height: 1.2))),
        Text('Disponible físico desde la apertura', style: TextStyle(color: c.muted)),
        const SizedBox(height: 16),
        CashGrid(minWidth: 122, children: [
          CashMetric(label: 'Ventas', value: v['salesCount'].toString(), icon: Icons.receipt_long_outlined, accent: c.onInk),
          CashMetric(label: 'Cobros en efectivo', value: money(number(v['cashSales']) + number(v['cashCollections'])), icon: Icons.payments_outlined, accent: c.onInk),
          CashMetric(label: 'Digital y tarjeta', value: cashValue(v, 'digitalIncome'), icon: Icons.credit_card_outlined, accent: c.onInk),
        ]),
        Divider(color: c.bar),
        CashLine('Total vendido', cashValue(v, 'total'), strong: true, color: c.onInk),
      ]),
    );
  }

  Widget _payments(Data v) => Card(
    child: ExpansionTile(
      leading: const ToneIcon(Icons.account_balance_wallet_outlined),
      title: const Text('Cobros por método'),
      subtitle: Text('Total cobrado: ${cashValue(v, 'income')}'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        CashGrid(children: [
          for (final m in repo.methods(v))
            CashMetric(label: m, value: money(methodAmount(v, 'paymentTotals', m) +
              methodAmount(v, 'collections', m)),
              icon: cashMethodIcon(m, physical: repo.physical(m, v), card: repo.card(m, v))),
          if (number(v['credit']) > 0)
            CashMetric(label: 'Crédito otorgado', value: cashValue(v, 'credit'),
              icon: Icons.request_quote_outlined),
        ]),
      ],
    ),
  );

  Widget _movements(Data v) {
    final list = (v['moves'] as List? ?? []).cast<Data>();
    return CashCard(title: 'Movimientos de dinero',
      subtitle: 'Ingresos adicionales, gastos y retiros',
      icon: Icons.swap_vert_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CashLine('Ingresos', cashValue(v, 'extraIncome')),
        CashLine('Egresos', cashValue(v, 'expenses')),
        CashLine('Retiros', cashValue(v, 'withdrawals')),
        const SizedBox(height: 10),
        ButtonGrid(children: [
          for (final (type, icon) in [('Ingreso', Icons.add_circle_outline), ('Egreso', Icons.remove_circle_outline), ('Retiro', Icons.outbox_outlined)])
            StackedButton(icon: icon, label: type, onPressed: busy ? null : () => movement(type)),
        ]),
        if (list.isEmpty) ...[
          const SizedBox(height: 12),
          Text('Sin movimientos adicionales', style: Theme.of(context).textTheme.bodySmall),
        ] else ExpansionTile(
          tilePadding: EdgeInsets.zero, title: Text('Ver movimientos (${list.length})'),
          children: [
            for(final m in list) ListTile(contentPadding: EdgeInsets.zero,
              title: Text('${m['type'] ?? 'Movimiento'} · ${m['note'] ?? ''}'),
              subtitle: Text('${m['method'] ?? 'Efectivo'} · ${displayStamp(m['at'])}'),
              trailing: Text(money(number(m['amount'])))),
          ],
        ),
      ]),
    );
  }

  Widget _count(Data v) {
    final c = Theme.of(context).colorScheme;
    final counted = cashInput(cash.text);
    final diff = counted == null ? null : counted - number(v['cash']).round();
    return CashCard(title: 'Arqueo de efectivo', icon: Icons.calculate_outlined,
      subtitle: 'Cuenta el dinero físico y compara con el esperado.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CashLine('Fondo de apertura', cashValue(v, 'opening')),
        CashLine('Efectivo de ventas', cashValue(v, 'cashSales')),
        CashLine('Abonos en efectivo', cashValue(v, 'cashCollections')),
        CashLine('Ingresos adicionales', cashValue(v, 'cashExtraIn')),
        CashLine('Egresos y retiros en efectivo', '- ${cashValue(v, 'cashExtraOut')}'),
        const Divider(),
        CashLine('Efectivo esperado', cashValue(v, 'cash'), strong: true),
        const SizedBox(height: 12),
        CashMoneyField(controller: cash, label: 'Efectivo contado', enabled: !busy, onChanged: countChanged),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft, child: OutlinedButton(
          onPressed: busy ? null : () {
            cash.text = decimal(number(v['cash']).round());
            countChanged();
          },
          child: const Text('Coincide con el esperado'))),
        const SizedBox(height: 10),
        Container(padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: diff == null ? c.surfaceContainerLow :
            diff < 0 ? c.errorContainer : c.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.md)),
          child: CashLine(diff == null ? 'Por contar' : diff == 0 ? 'Caja cuadrada' : diff < 0 ? 'Faltante' : 'Sobrante',
            diff == null ? '—' : money(diff.abs()), strong: true,
            color: diff != null && diff < 0 ? c.onErrorContainer : null)),
      ]),
    );
  }

  Widget _reconcile(Data current, Data v) => CashCard(
    title: 'Saldos digitales', subtitle: 'Consulta tus aplicaciones y declara el saldo real, si deseas.',
    icon: Icons.smartphone_outlined,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for(final m in repo.digitalMethods(current))
        if (showUnusedDigital || methodAmount(v, 'openingMethods', m) != 0 ||
          methodAmount(v, 'paymentTotals', m) != 0 || methodAmount(v, 'collections', m) != 0 ||
          methodAmount(v, 'methodMoves', m) != 0 ||
          (digital[m]?.text.trim().isNotEmpty ?? false)) Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CashLine(m, money(methodAmount(v, 'expectedMethods', m)), strong: true),
            Text('Inicial ${money(methodAmount(v, 'openingMethods', m))} · Cobrado ${money(methodAmount(v, 'paymentTotals', m) + methodAmount(v, 'collections', m))}'),
            const SizedBox(height: 4),
            if (methodAmount(v, 'methodMoves', m) != 0)
              CashLine('Otros movimientos', money(methodAmount(v, 'methodMoves', m))),
            const SizedBox(height: 10),
            CashMoneyField(controller: fieldFor(m), label: 'Saldo real (opcional)',
              enabled: !busy, onChanged: changed),
            const SizedBox(height: 6),
            Text(cashInput(fieldFor(m).text) == null ? 'Sin revisar' :
              'Diferencia: ${money(cashInput(fieldFor(m).text)! - methodAmount(v, 'expectedMethods', m))}'),
          ]),
        ),
      ),
      TextButton.icon(onPressed: busy ? null : () => setState(() => showUnusedDigital = !showUnusedDigital),
        icon: Icon(showUnusedDigital ? Icons.expand_less : Icons.expand_more),
        label: Text(showUnusedDigital ? 'Ocultar métodos sin operaciones' : 'Mostrar todos los métodos')),
    ]),
  );

  Widget _closeCard() {
    final counted = cashInput(cash.text);
    final left = cashInput(remaining.text);
    final valid = counted != null && left != null && left <= counted &&
        _digitalValues(session) != null;
    return CashCard(title: 'Cerrar turno', icon: Icons.lock_outline,
      subtitle: 'Decide cuánto efectivo dejas para la próxima apertura.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CashMoneyField(controller: remaining, label: 'Dinero para el próximo turno', enabled: !busy, onChanged: () {
          remainingEdited = true;
          changed();
        }),
        if (counted != null && left != null && left > counted)
          Text('El dinero para el próximo turno no puede superar el efectivo contado.',
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 10),
        CashLine('Dinero que retiras al cierre', counted == null || left == null || left > counted
          ? '—' : money(counted - left), strong: true),
        const SizedBox(height: 12),
        TextField(controller: note, maxLines: 3, enabled: !busy,
          decoration: const InputDecoration(labelText: 'Nota de cierre (opcional)')),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: busy || !valid ? null : close,
          icon: const Icon(Icons.lock_outline), label: const Text('Cerrar caja')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(onPressed: busy || !AppFeatures.pdfAvailable ? null : () => report(print: true),
            icon: const Icon(Icons.print_outlined), label: const Text('Imprimir')),
          OutlinedButton.icon(onPressed: busy ? null : report,
            icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(AppFeatures.pdfAvailable ? 'PDF' : 'Detalle')),
        ]),
      ]),
    );
  }

  Widget _results(Data v) => Card(child: ExpansionTile(
    leading: const ToneIcon(Icons.insights_outlined),
    title: const Text('Resultado del turno'),
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    children: [
      CashLine('Vendido', cashValue(v, 'total')),
      CashLine('Cobrado', cashValue(v, 'income')),
      CashLine('Ganancia bruta', cashValue(v, 'grossProfit')),
      CashLine('Gastos operativos', cashValue(v, 'expenses')),
      const Divider(),
      CashLine('Ganancia neta estimada', cashValue(v, 'netProfit'), strong: true),
      const SizedBox(height: 4),
      Text('Los retiros no son gastos. La ganancia se calcula con los costos registrados.',
        style: Theme.of(context).textTheme.bodySmall),
    ],
  ));

  // Recuperación de una copia antigua incompleta, sin crear otra pantalla.
  Future<void> restoreDefaultBox() async {
    if (await _save(repo.ensureDefaultBox) && mounted) {
      setState(() {
        selected = repo.boxes.firstOrNull;
        _resetDraft();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = session;
    final v = current == null ? null : repo.summary(current);
    final c = Theme.of(context).colorScheme;
    // En celular y tablet el shell ya pone la barra con el toldo, igual que en
    // Historial; las acciones van junto al estado de la caja.
    final inShell = widget.embedded && !AppLayout.desk(context);
    final actions = <Widget>[
        if (opened) ...[
          IconButton(tooltip: 'Imprimir cuadre', onPressed: busy || !AppFeatures.pdfAvailable ? null : () => report(print: true), icon: const Icon(Icons.print_outlined)),
          IconButton(tooltip: AppFeatures.pdfAvailable ? 'Ver PDF' : 'Ver detalle', onPressed: busy ? null : report, icon: const Icon(Icons.picture_as_pdf_outlined)),
        ],
        if (current != null)
          PopupMenuButton<String>(
            tooltip: 'Opciones de apertura', enabled: !busy,
            onSelected: (value) => adjustOpening(cancel: value == 'cancel'),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'correct', child: ListTile(
                contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined), title: Text('Corregir apertura'))),
              PopupMenuItem(value: 'cancel', enabled: repo.canCancel(current), child: const ListTile(
                contentPadding: EdgeInsets.zero, leading: Icon(Icons.cancel_outlined), title: Text('Anular apertura'))),
            ],
          )
    ];
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: inShell ? null : AppBar(
        automaticallyImplyLeading: !widget.embedded,
        // Dentro del shell se integra al fondo: la barra principal ya existe.
        backgroundColor: widget.embedded ? Colors.transparent : null,
        foregroundColor: widget.embedded ? Theme.of(context).colorScheme.onSurface : null,
        titleTextStyle: widget.embedded
            ? displayType(19, height: 1.2, color: Theme.of(context).colorScheme.onSurface) : null,
        shape: widget.embedded ? const Border() : null,
        titleSpacing: widget.embedded ? 24 : null,
        title: const Text('Cuadre de caja'), actions: actions),
      body: SafeArea(minimum: EdgeInsets.only(top: widget.embedded ? 0 : 8), child: LayoutBuilder(builder: (_, bounds) {
        final wide = bounds.maxWidth >= 900 && v != null;
        final left = <Widget>[
          if (selected == null) FilledButton.icon(onPressed: busy ? null : restoreDefaultBox, icon: const Icon(Icons.lock_open_outlined), label: const Text('Restablecer caja principal'))
          else if (v == null) _opening()
          else ...[
            if (repo.boxes.length > 1) _boxPicker(),
            _summary(v), _payments(v), _movements(v),
          ],
        ];
        final right = <Widget>[
          if (v != null && current != null) ...[
            _count(v),
            if (repo.digitalMethods(current).isNotEmpty) _reconcile(current, v),
            _closeCard(),
            _results(v),
          ],
          if (!widget.returnAfterOpen) _historyTile(),
        ];
        Widget column(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: child),
        ]);
        return SingleChildScrollView(controller: scroll, padding: EdgeInsets.all(bounds.maxWidth >= 700 ? 24 : 16),
          child: Align(alignment: widget.embedded && !inShell ? Alignment.topLeft : Alignment.topCenter,
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: wide ? AppSpace.page : 620),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (busy) const LinearProgressIndicator(),
              if (v != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [
                Icon(Icons.circle, color: c.primary, size: 12),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${selected ?? 'Caja principal'} abierta', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
                  Text('Desde ${displayStamp(v['start'])} · Fondo ${cashValue(v, 'opening')}', style: Theme.of(context).textTheme.bodySmall),
                ])),
                if (inShell) IconButtonTheme(
                  data: IconButtonThemeData(style: IconButton.styleFrom(
                    foregroundColor: c.primary, visualDensity: VisualDensity.compact)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: actions)),
              ])),
              if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: column(left)), const SizedBox(width: 18), Expanded(child: column(right)),
              ]) else column([...left, ...right]),
            ]),
          )),
        );
      })),
    ));
  }
}
