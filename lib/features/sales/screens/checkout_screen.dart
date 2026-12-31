// Pantalla de revisión y cobro. No descuenta stock: devuelve los datos
// validados al módulo de ventas, que registra la operación con Shop.commit.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/cash/repositories/cash_repository.dart';
import 'package:pos_pro/features/cash/widgets/cash_widgets.dart';
import 'package:pos_pro/features/directories/repositories/contact_repository.dart';
import 'package:pos_pro/features/directories/widgets/quick_client_sheet.dart';
import 'package:pos_pro/features/sales/widgets/payment_arrivals.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/compact_dropdown.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

import '../models/checkout_amounts.dart';

class CheckoutScreen extends StatefulWidget {
  final Shop shop;
  final int subtotal, discount;
  final String note;
  final String? initialCustomer;
  final bool credit;
  final List<Data> lines;
  final Future<bool> Function(String box) ensureOpen;
  final Future<bool> Function(void Function())? saveCustomer;
  final Future<bool> Function(Data)? onComplete;
  /// Pagos leídos de Yape y Plin; se reemplaza en las pruebas.
  final Future<List<PaymentNotice>> Function() arrivals;
  const CheckoutScreen({super.key, required this.shop, required this.subtotal,
    required this.discount, required this.note, required this.credit,
    required this.lines, required this.ensureOpen, this.saveCustomer, this.onComplete, this.initialCustomer,
    this.arrivals = PaymentNotices.recent});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  List<String> get methods => widget.shop.names('payments').toSet().toList();
  List<String> get boxes => widget.shop.names('boxes').toSet().toList();
  late String method = methods.firstOrNull ?? '';
  late String box = boxes.where((n) => widget.shop.session(n) != null).firstOrNull ?? boxes.firstOrNull ?? '';
  late String seller = widget.shop.names('staff').firstOrNull ?? '';
  late String customer = widget.shop.names('customers').contains(widget.initialCustomer)
      ? widget.initialCustomer! : widget.credit ? '' : 'Público general';
  late final discount = TextEditingController(text: decimal(widget.discount));
  late final note = TextEditingController(text: widget.note);
  final received = TextEditingController();
  final parts = <String, TextEditingController>{};
  final codes = <String, TextEditingController>{};
  final selected = <String>{};
  bool percent = false, verified = false, busy = false;
  // Avisos de Yape y Plin: los que hay, los ya vistos y el elegido por método.
  List<PaymentNotice> arrived = const [];
  Set<String>? _seen;
  final _picked = <String, PaymentNotice>{};
  Timer? _watch;
  bool _asking = false, _qrOpen = false;
  // Foto del yape del cliente, cuando no hay cómo comprobarlo ahora.
  String proof = '';
  // La persona confirmó que puso ese sencillo en la caja.
  int fund = 0;
  String decimal(int amount) => (amount / 100).toStringAsFixed(2);
  int? get reduction => checkoutDiscount(widget.subtotal, discount.text, percent: percent);
  int get net => widget.subtotal - (reduction ?? 0);
  bool cashMethod(String m) => isCashMethod(widget.shop, m);
  TextEditingController part(String name) => parts.putIfAbsent(name, TextEditingController.new);

  Map<String, int>? get paymentDraft {
    if (widget.credit) return {};
    if (method == 'Mixto') {
      return mixedAmounts({for (final m in selected) if (methods.contains(m)) m: part(m).text});
    }
    return methods.contains(method) && net > 0 ? {method: net} : {};
  }
  Map<String, int> get payments => paymentDraft ?? {};
  int get cashDue => payments.entries.where((e) => cashMethod(e.key))
      .fold<int>(0, (a, e) => a + e.value);
  int get inBox => number(widget.shop.session(box)?['cash']).round();
  int get missing {
    final entered = cashInput(received.text);
    if (cashDue <= 0 || entered == null || widget.shop.session(box) == null) return 0;
    return missingChange(received: entered, due: cashDue, inBox: inBox);
  }
  bool get hasDigital => payments.keys.any((m) => !cashMethod(m));
  Iterable<String> get _digital => payments.keys.where((m) => !cashMethod(m));
  PaymentNotice? pickedFor(String m) {
    final p = _picked[m];
    final due = payments[m];
    return p != null && due != null && p.cents >= due ? p : null;
  }
  /// Vuelto en efectivo de quien pagó de más con Yape o Plin.
  Map<String, int> get overpaid => {
    for (final m in payments.keys)
      if ((pickedFor(m)?.cents ?? 0) > payments[m]!) m: pickedFor(m)!.cents - payments[m]!,
  };
  int get cashBack => overpaid.values.fold(0, (a, b) => a + b);
  /// Comprobado a mano, o cada pago digital con su aviso elegido.
  bool get confirmed => verified ||
      (hasDigital && _digital.every((m) => pickedFor(m) != null));
  bool get valid => reduction != null && boxes.contains(box) &&
    widget.shop.names('staff').contains(seller) &&
    (customer == 'Público general' || widget.shop.names('customers').contains(customer)) &&
    (widget.credit ? customer != 'Público general' && customer.isNotEmpty :
      paymentDraft != null && amountSum(payments) == net &&
      (method != 'Mixto' || payments.length >= 2) &&
      (cashDue == 0 || (cashInput(received.text) ?? -1) >= cashDue) &&
      (missing == 0 || fund == missing) &&
      (widget.shop.session(box) == null || cashBack <= inBox) &&
      (!hasDigital || confirmed || proof.isNotEmpty));

  @override
  void initState() {
    super.initState();
    PaymentNotices.checkoutOpen = !widget.credit;
    if (!widget.credit) _watch = Timer.periodic(const Duration(seconds: 3), (_) => _look());
  }

  /// Busca pagos nuevos mientras se cobra con Yape o Plin.
  Future<void> _look() async {
    if (_asking || busy || !mounted || !payments.keys.any(qrProvider)) return;
    _asking = true;
    try {
      final found = await widget.arrivals();
      if (!mounted) return;
      final ids = {for (final p in found) p.id};
      final fresh = _seen == null ? <String>{} : ids.difference(_seen!);
      _seen = {...?_seen, ...ids};
      if (found.isEmpty && arrived.isEmpty) return;
      setState(() => arrived = found);
      // Suena y cierra el QR para que se vea quién pagó.
      final news = payments.keys.where(qrProvider).any((m) => pickedFor(m) == null &&
          paymentsOf(m).any((p) => fresh.contains(p.id)));
      if (news) {
        Sounds.play(AppSound.scan);
        if (_qrOpen) Navigator.pop(context);
      }
    } finally {
      _asking = false;
    }
  }

  List<PaymentNotice> paymentsOf(String m) => paymentsFor(arrived, provider(m), payments[m] ?? 0,
    except: {for (final e in _picked.entries) if (e.key != m) e.value.id});

  void _pick(String m, PaymentNotice p) {
    final extra = p.cents - (payments[m] ?? 0);
    if (widget.shop.session(box) != null && extra + cashBack > inBox) {
      showNotice(context, 'En la caja hay ${money(inBox)}: no alcanza para ${money(extra)} de '
          'vuelto. Devuélvelo por $m y marca que comprobaste el pago.', tone: NoticeTone.error);
      return;
    }
    setState(() {
      _picked[m] = p;
      final field = codes.putIfAbsent(m, TextEditingController.new);
      if (field.text.isEmpty) field.text = p.code;
    });
  }

  Widget arrivalsOf(String m) => PaymentArrivals(due: payments[m] ?? 0,
    picked: pickedFor(m), payments: paymentsOf(m),
    onPick: busy ? null : (p) => _pick(m, p),
    onUndo: busy ? null : () => setState(() {
      final p = _picked.remove(m);
      if (p != null && codes[m]?.text == p.code) codes[m]!.clear();
    }));

  Future<void> _takeProof(ImageSource source) async {
    try {
      final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(source: source,
        maxWidth: 900, maxHeight: 1400, imageQuality: 70));
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) setState(() => proof = base64Encode(bytes));
    } catch (_) {
      if (mounted) showNotice(context, 'No se pudo cargar la foto.');
    }
  }

  /// Plan B: guarda la foto y deja la venta por confirmar.
  Widget proofCard() {
    final theme = Theme.of(context);
    if (proof.isEmpty) {
      return Padding(padding: const EdgeInsets.only(top: 4), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('¿No puedes comprobarlo ahora? Guarda una foto del pago del cliente.',
          style: theme.textTheme.bodySmall),
        Wrap(spacing: 8, children: [
          TextButton.icon(onPressed: busy ? null : () => _takeProof(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined), label: const Text('Tomar foto')),
          TextButton.icon(onPressed: busy ? null : () => _takeProof(ImageSource.gallery),
            icon: const Icon(Icons.image_outlined), label: const Text('Subir captura')),
        ]),
      ]));
    }
    return Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(children: [
        SizedBox(width: 56, height: 72, child: StoredImage(proof, cacheWidth: 200)),
        const SizedBox(width: 12),
        const Expanded(child: Text('La venta quedará por confirmar. Una captura se puede '
            'falsificar: revisa después que el dinero llegó.')),
        IconButton(tooltip: 'Quitar foto', onPressed: busy ? null : () => setState(() => proof = ''),
          icon: const Icon(Icons.close)),
      ]));
  }

  @override
  void dispose() {
    _watch?.cancel();
    PaymentNotices.checkoutOpen = false;
    discount.dispose(); note.dispose(); received.dispose();
    for (final c in [...parts.values, ...codes.values]) { c.dispose(); }
    super.dispose();
  }
  void changed() => setState(() => verified = false);
  void fillRemainder(String m) {
    final current = mixedAmounts({for (final k in selected)
      if (k != m) k: part(k).text});
    if (current == null) return;
    final rest = remainingFor(net, current, m);
    setState(() { part(m).text = decimal(rest > 0 ? rest : 0); verified = false; });
  }

  Future<void> finish({bool quote = false}) async {
    if (busy || reduction == null || (!quote && !valid)) return;
    if (quote && customer != 'Público general' && !widget.shop.names('customers').contains(customer)) return;
    FocusScope.of(context).unfocus();
    if (!quote && widget.shop.session(box) == null) {
      setState(() => busy = true);
      bool opened = false;
      try { opened = await widget.ensureOpen(box); }
      finally { if (mounted) setState(() => busy = false); }
      if (!mounted || !opened) return; // conserva importe, descuento y medios.
      if (!mounted) return;
      if (missing > 0 && fund != missing) {
        setState(() {});
        showNotice(context, 'No hay sencillo para el vuelto. Revisa el efectivo recibido.');
        return;
      }
      if (cashBack > inBox) {
        setState(() {});
        showNotice(context, 'No hay efectivo en la caja para dar ${money(cashBack)} de vuelto.');
        return;
      }
      if (!valid || widget.shop.session(box) == null) return;
    }
    if (!mounted) return;
    final result = <String, dynamic>{
      'box': box, 'seller': seller, 'customer': customer,
      'discount': reduction!, 'note': note.text, 'payments': payments,
      'received': cashDue > 0 ? cashInput(received.text) : null, 'quote': quote,
      'changeFund': quote ? 0 : missing,
      'overpaid': quote ? const <String, int>{} : overpaid,
      if (!quote && hasDigital && !confirmed && proof.isNotEmpty) 'proof': proof,
      'references': <String, String>{
        for (final m in payments.keys)
          if (qrProvider(m) && (codes[m]?.text.trim() ?? '').isNotEmpty) m: codes[m]!.text.trim(),
      },
    };
    // Persistencia antes de cerrar: mantiene efectivo, pagos mixtos y cliente
    // si falla una validación de stock o la transacción local.
    if (!quote && widget.onComplete != null) {
      setState(() => busy = true);
      bool ok = false;
      try {
        ok = await widget.onComplete!(result);
      } catch (_) {
        ok = false;
      } finally {
        if (mounted) setState(() => busy = false);
      }
      if (!mounted) return;
      if (!ok) {
        showNotice(context, 'No se registró la venta. Revisa los datos y vuelve a intentar.');
        return;
      }
    }
    if (!quote) {
      unawaited(PaymentNotices.use([
        for (final m in payments.keys) if (pickedFor(m) != null) pickedFor(m)!.id,
      ]));
    }
    if (mounted) Navigator.pop(context, result);
  }

  Widget dropdown(String label, String value, List<String> choices, ValueChanged<String> change) =>
    DropdownButtonFormField<String>(key: ValueKey('$label:$value'), initialValue: choices.contains(value) ? value : null,
      decoration: InputDecoration(labelText: label), hint: Text(label), isExpanded: true,
      items: [for (final v in choices) DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))],
      onChanged: busy ? null : (v) { if (v != null) setState(() => change(v)); });

  Widget order() => TicketCard(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Detalle de venta', style: Theme.of(context).textTheme.titleLarge),
      Text('${widget.lines.length} productos o servicios',
        style: Theme.of(context).textTheme.bodySmall),
      const TicketDivider(),
      for (final line in widget.lines) Padding(padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${line['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${qty(line['qty'])} ${line['unit'] ?? 'Unidad'}', style: Theme.of(context).textTheme.bodySmall),
          ])),
          const SizedBox(width: 8), Text(money(number(line['amount'])), style: const TextStyle(fontWeight: FontWeight.w700)),
        ])),
      const TicketDivider(),
      CashLine('Subtotal', money(widget.subtotal)),
      CashLine('Descuento', money(reduction ?? 0)),
      ExpansionTile(tilePadding: EdgeInsets.zero, leading: const Icon(Icons.local_offer_outlined), title: const Text('Descuento y nota'),
        children: [
          SegmentedButton<bool>(showSelectedIcon: false, segments: const [
            ButtonSegment(value: false, label: Text('Importe S/')),
            ButtonSegment(value: true, label: Text('Porcentaje %')),
          ], selected: {percent}, onSelectionChanged: busy ? null : (v) => setState(() {
            percent = v.first; discount.text = '0'; verified = false;
          })),
          const SizedBox(height: 12),
          TextField(controller: discount, enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: moneyInput,
            decoration: InputDecoration(labelText: 'Descuento', suffixText: percent ? '%' : 'S/',
              errorText: reduction == null ? 'Descuento inválido' : null),
            onChanged: (_) => changed()),
          const SizedBox(height: 12),
          TextField(controller: note, enabled: !busy, maxLines: 2,
            decoration: InputDecoration(labelText: widget.credit ? 'Observaciones del crédito (opcional)' : 'Nota de venta (opcional)')),
        ]),
      const SizedBox(height: 8),
      RegisterDisplay(label: 'Total', cents: net),
    ]));

  Future<void> addCustomer() async {
    if (busy) return;
    final repo = ContactRepository(widget.shop, widget.saveCustomer ?? (change) async {
      await widget.shop.commit(change);
      return true;
    });
    final result = await showQuickClientSheet(context, repo);
    if (mounted && result != null) setState(() => customer = result);
  }

  Widget customerCard() => CashCard(title: 'Datos de la operación', icon: Icons.person_outline,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: CompactDropdown(label: widget.credit ? 'Seleccionar cliente' : 'Cliente', value: customer, options: [if (!widget.credit) 'Público general', ...widget.shop.names('customers').where((n) => n != 'Público general').toSet()], onChanged: busy ? null : (v) => setState(() => customer = v), onAdd: busy ? null : addCustomer, addTooltip: 'Nuevo cliente'))]),
      if (boxes.length > 1) ...[
        const SizedBox(height: 12), dropdown('Caja', box, boxes, (v) => box = v),
      ] else if (box.isNotEmpty) CashLine('Caja', box),
      if (widget.shop.session(box) == null) Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(box.isEmpty ? 'Crea una caja en Ajustes.' : 'Se solicitará la apertura antes de registrar la venta.',
          style: Theme.of(context).textTheme.bodySmall)),
      if (widget.shop.names('staff').length > 1) ...[
        const SizedBox(height: 12), dropdown('Vendedor', seller, widget.shop.names('staff'), (v) => seller = v),
      ] else if (seller.isNotEmpty) CashLine('Vendedor', seller),
    ]));

  String provider(String m) =>
    (widget.shop.find('payments', m)?['qrProvider'] ?? m).toString().trim().toLowerCase();
  bool qrProvider(String m) => const ['yape', 'plin'].contains(provider(m));
  String qrImage(String m) {
    final row = widget.shop.find('payments', m);
    final own = (row?['image'] ?? '').toString().trim();
    if (own.isNotEmpty) return own;
    return (widget.shop.rows('payments').where((p) =>
      (p['qrProvider'] ?? p['name'] ?? '').toString().trim().toLowerCase() == provider(m) &&
      (p['image'] ?? '').toString().trim().isNotEmpty).firstOrNull?['image'] ?? '').toString();
  }
  /// Venta anterior con el mismo número de operación. Los códigos de tres
  /// dígitos se repiten con normalidad, por eso solo se comparan los largos.
  Data? usedCode(String m) {
    final code = codes[m]?.text.trim() ?? '';
    if (code.length < 6) return null;
    return widget.shop.rows('sales').where((v) => v['voided'] != true &&
      ((v['paymentRefs'] as Map?)?.values.contains(code) ?? false)).firstOrNull;
  }

  Widget codeField(String m) {
    final used = usedCode(m);
    return Padding(padding: const EdgeInsets.only(top: 12), child: TextField(
      controller: codes.putIfAbsent(m, TextEditingController.new), enabled: !busy,
      keyboardType: TextInputType.number, maxLength: 20,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: 'Código de $m (opcional)', counterText: '', helperMaxLines: 2, errorMaxLines: 2,
        helperText: 'Código de seguridad o número de operación',
        errorText: used == null ? null
            : 'Este número ya se usó en la venta #${used['id']}. Revisa que sea un pago nuevo.'),
      onChanged: (_) => setState(() {})));
  }

  Future<void> showQr(String m, int amount) async {
    final raw = qrImage(m);
    _qrOpen = true;
    await adaptiveModal<void>(context, SingleChildScrollView(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Cobrar con $m', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(money(amount), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Center(child: raw.isEmpty ? const Text('No hay un QR configurado. Súbelo en Ajustes > Métodos de pago.') : _QrImage(raw: raw)),
        const SizedBox(height: 12),
        Text('Espera a que el pago aparezca en tu propio $m. No te guíes por la captura del cliente: '
          'compara el monto y el código en tu celular.'),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ])));
    _qrOpen = false;
  }

  /// La caja no alcanza para el vuelto: se paga exacto o se agrega sencillo.
  Widget changeWarning() {
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final short = missing, added = fund == short;
    return Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.md),
        color: added ? color.primaryContainer : color.errorContainer),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(added ? 'Se agregarán ${money(short)} de sencillo a la caja'
            : 'Te faltan ${money(short)} para dar vuelto',
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700,
            color: added ? color.onPrimaryContainer : color.onErrorContainer)),
        const SizedBox(height: 4),
        Text(added ? 'Quedarán anotados como ingreso, no como venta.'
            : 'En la caja hay ${money(inBox)}. Pide el monto exacto, cobra con otro '
              'método o agrega sencillo de tu bolsillo.',
          style: TextStyle(color: added ? color.onPrimaryContainer : color.onErrorContainer)),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: busy ? null : () => setState(() => fund = added ? 0 : short),
          child: Text(added ? 'Quitar' : 'Agregar ${money(short)} a la caja')),
      ]));
  }

  Widget paymentCard() {
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final pending = net - amountSum(payments);
    final entered = cashInput(received.text);
    return CashCard(title: widget.credit ? 'Venta a crédito' : 'Forma de cobro',
      icon: Icons.payments_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.credit) const Text('El total quedará pendiente de pago en la cuenta del cliente.')
        else ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [...methods, if (methods.length > 1) 'Mixto'])
              ChoiceChip(label: Text(m),
                avatar: Icon(m == 'Mixto' ? Icons.call_split : cashMethodIcon(m,
                  physical: cashMethod(m), card: isCardMethod(widget.shop, m)), size: 18),
                selected: method == m, onSelected: busy ? null : (_) => setState(() {
                  method = m; verified = false; received.clear();
                  if (m == 'Mixto' && selected.isEmpty && methods.contains('Efectivo')) selected.add('Efectivo');
                })),
          ]),
          if (method == 'Mixto') ...[
            const SizedBox(height: 18),
            Text('Combina los métodos que usará el cliente', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in methods) FilterChip(avatar: Icon(cashMethodIcon(m, physical: cashMethod(m), card: isCardMethod(widget.shop, m)), size: 17), label: Text(m), selected: selected.contains(m),
                onSelected: busy ? null : (on) => setState(() {
                  if (on) {selected.add(m);} else {selected.remove(m); part(m).clear();}
                  verified = false; received.clear();
                })),
            ]),
            for (final m in methods.where(selected.contains)) Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: CashMoneyField(controller: part(m), label: m, enabled: !busy,
                    onChanged: changed)),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: busy ? null : () => fillRemainder(m), child: const Text('Resto')),
                ]),
                if (qrProvider(m) && (payments[m] ?? 0) > 0)
                  Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                    onPressed: busy ? null : () => showQr(m, payments[m]!),
                    icon: const Icon(Icons.qr_code_2), label: Text('Mostrar QR de $m'))),
                if (qrProvider(m) && (payments[m] ?? 0) > 0) ...[arrivalsOf(m), codeField(m)],
              ]),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: net > 0 ? (amountSum(payments) / net).clamp(0.0, 1.0).toDouble() : 0),
            const SizedBox(height: 6),
            CashLine(pending == 0 ? 'Importe asignado' : pending > 0 ? 'Falta asignar' : 'Exceso asignado',
              money(pending == 0 ? net : pending.abs()), strong: true,
              color: pending == 0 ? color.primary : color.error),
            if (payments.length < 2) const Text('Selecciona al menos dos métodos con importes positivos.'),
          ] else if (payments.containsKey(method) && qrProvider(method))
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: busy ? null : () => showQr(method, net),
                icon: const Icon(Icons.qr_code_2), label: Text('Mostrar QR de $method')),
              arrivalsOf(method),
              codeField(method),
            ]),
          if (cashDue > 0) ...[
            const SizedBox(height: 18),
            const Divider(),
            CashLine('Por cobrar en efectivo', money(cashDue), strong: true),
            const SizedBox(height: 8),
            CashMoneyField(controller: received, label: 'Efectivo recibido', enabled: !busy,
              onChanged: () => setState(() {})),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              ActionChip(label: const Text('Exacto'), onPressed: busy ? null : () => setState(() => received.text = decimal(cashDue))),
              for (final bill in [5, 10, 20, 50, 100, 200])
                ActionChip(label: Text('S/ $bill'), onPressed: busy ? null : () => setState(() => received.text = '$bill')),
            ]),
            const SizedBox(height: 10),
            Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(
              color: entered == null || entered < cashDue ? color.surfaceContainerHigh : color.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md)),
              child: CashLine(entered == null ? 'Vuelto' : entered < cashDue ? 'Falta efectivo' : 'Vuelto',
                entered == null ? '—' : money((entered - cashDue).abs()), strong: true)),
            if (missing > 0) changeWarning(),
          ],
          if (hasDigital) CheckboxListTile(contentPadding: EdgeInsets.zero,
            value: confirmed, onChanged: busy ? null : (v) => setState(() => verified = v == true),
            title: const Text('Comprobé los pagos no efectivos'),
            subtitle: const Text('Mira tu propio celular, no la captura del cliente')),
          if (hasDigital && !confirmed) proofCard(),
        ],
      ]));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: AppBar(title: Text(widget.credit ? 'Venta a crédito' : 'Revisar venta'),
        leading: IconButton(tooltip: 'Regresar', onPressed: busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.arrow_back))),
      body: SafeArea(child: LayoutBuilder(builder: (_, constraints) {
        final wide = constraints.maxWidth >= 850;
        final left = Column(children: [if (widget.credit) ...[customerCard(), const SizedBox(height: 12), order()] else ...[order(), const SizedBox(height: 12), customerCard()]]);
        final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          paymentCard(), const SizedBox(height: 12),
          if (!widget.credit) OutlinedButton.icon(onPressed: busy || reduction == null ? null : () => finish(quote: true),
            icon: const Icon(Icons.request_quote_outlined), label: const Text('Crear cotización')),
        ]);
        return SingleChildScrollView(padding: EdgeInsets.all(wide ? 24 : 16),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1100),
            child: wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: left), const SizedBox(width: 18), Expanded(child: right),
            ]) : Column(children: [left, const SizedBox(height: 12), right]))));
      })),
      bottomNavigationBar: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ChargeButton(onPressed: valid && !busy ? () => finish() : null,
          label: busy ? 'Procesando…'
              : '${widget.credit ? 'Registrar crédito' : 'Confirmar venta'} · ${money(net)}'))),
    ));
  }
}

class _QrImage extends StatelessWidget {
  final String raw;
  const _QrImage({required this.raw});
  @override
  Widget build(BuildContext context) {
    return Container(color: paper, padding: const EdgeInsets.all(12),
      child: StoredImage(raw, height: 210, cacheWidth: 640,
        fallback: const Text('QR no disponible')));
  }
}
