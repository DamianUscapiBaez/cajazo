// GUÍA DE MANTENIMIENTO: Gestiona carrito, interfaz de venta y checkout. Cambios de stock deben coordinarse con el guardado de la venta.
// Cajita | Carrito, cobro, turnos de caja e informes.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/services/documents/documents.dart' show ticket;
import 'package:pos_pro/services/printers/printer_service.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/lot_selection.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

import 'checkout_screen.dart';
import 'sale_receipt_screen.dart';

/// Carrito, cobro, turnos de caja e informes.
mixin SalesModule on WorkspaceState {
  /// Agrega un producto al carrito aplicando las restricciones de disponibilidad.
  @override
  void addProductToCart(Data p, {AppSound? sound = AppSound.add}) {
    if (p['archived'] == true) {
      Sounds.play(AppSound.error);
      toast('Este producto está archivado');
      return;
    }
    if (_measure(p) != null) { quantity(p); return; }
    final code = p['sku'];
    final n = (cart[code] ?? 0) + 1;
    if (!stockAvailable(p, n)) {
      Sounds.play(AppSound.error);
      toast('Stock insuficiente');
      return;
    }
    cart[code] = n;
    if (sound != null) Sounds.play(sound);
    HapticFeedback.selectionClick();
    refresh();
  }

  @override
  int get total => cart.entries.fold<int>(
    0,
    (sum, e) {
      final p = cartProduct(e.key);
      return p == null ? sum : sum + s.lineTotal(p, e.value);
    },
  );
  @override
  Future<void> quantity(Data p) async {
    final code = p['sku'].toString();
    final measure = _measure(p);
    final stock = number(p['stock']);
    final start = cart[code] ?? (measure != null && stock > 0 && stock < 1 ? stock : 1);
    final result = await adaptiveModal<num>(context,
      _QuantityPanel(product: p, current: start, measure: measure, shop: s));
    if (result == null || !mounted) return;
    cart[code] = result;
    // Desde el lector suena el lector; aquí solo si la venta está a la vista.
    if (ModalRoute.of(context)?.isCurrent ?? true) Sounds.play(AppSound.add);
    refresh();
  }

  List<String>? _measure(Data p) => switch ('${p['unit']}'.toLowerCase()) {
    'kg' => ['kg','g'], 'gramo' => ['g','kg'], 'litro' => ['L','ml'],
    'mililitro' => ['ml','L'], 'metro' => ['m','cm'], _ => null,
  };

  bool canAdd(Data p) {
    final available = tracksLots(p) ? availableLotUnits(p) / 1000 : number(p['stock']);
    final step = _measure(p) != null && available > 0 && available < 1 ? available : 1;
    return stockAvailable(p, (cart[p['sku']] ?? 0) + step);
  }
  Future<void> selectProduct(Data p) async {
    final options = s.rows('products').where((v) => v['archived'] != true && productGroup(v) == productGroup(p)).toList();
    if (options.length > 1) {
      final chosen = await adaptiveModal<Data>(context, Builder(builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
        Text('Selecciona una presentación', style: Theme.of(ctx).textTheme.titleLarge),
        for (final v in options) ListTile(
          leading: photo(v, size: 44),
          title: Text(productDisplayName(v)),
          subtitle: Text('Disponible: ${qty(tracksLots(v) ? availableLotUnits(v) / 1000 : number(v['stock']))} ${v['unit']}'),
          trailing: Text(money(s.unitPrice(v, 1))),
          enabled: canAdd(v),
          onTap: canAdd(v) ? () => Navigator.pop(ctx, v) : null,
        ),
      ])));
      if (chosen == null || !mounted) return;
      p = chosen;
    }
    if(_measure(p)!=null){await quantity(p);}else{addProductToCart(p);}
  }

  @override
  Future<void> variableSale() async {
    final d = await form('Venta variable', [const F('name','Producto o servicio'), const F('price','Precio unitario',type:'money'), const F('qty','Cantidad',type:'quantity'), const F('cost','Costo unitario (opcional)',type:'money',optional:true)], initial:{'qty':'1','cost':'0'}, check:(v)=>cents(v['price'])<=0 || number(v['qty'])<=0 || cents(v['cost'])<0 ? 'Revisa precio, costo y cantidad' : null);
    if (d == null || !mounted) return;
    final id = 'VARIABLE-${uid()}';
    variableProducts[id] = {...d,'sku':id,'unit':'Unidad','stock':d['qty'],'allowBackorder':'Sí','variable':true};
    cart[id] = number(d['qty']);
    Sounds.play(AppSound.add);
    refresh();
  }

  @override
  Widget cartLine(String code, VoidCallback redraw) {
    final p = cartProduct(code);
    final count = cart[code] ?? 0;
    if (p == null || count <= 0) return const SizedBox.shrink();
    void change(num value) {
      if (value <= 0) {
        cart.remove(code); variableProducts.remove(code);
      } else {
        cart[code] = value;
      }
      refresh();
      redraw();
    }
    final theme = Theme.of(context);
    final measured = _measure(p) != null;
    final available = measured || stockAvailable(p, count + 1);
    Widget step(IconData icon, String tip, VoidCallback? tap) => IconButton(
      tooltip: tip,
      onPressed: tap,
      iconSize: 18,
      style: IconButton.styleFrom(minimumSize: const Size(40, 40), padding: EdgeInsets.zero),
      icon: Icon(icon),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        photo(p, size: 48),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(productDisplayName(p), maxLines: 2,
              overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall)),
            const SizedBox(width: 8),
            Text(money(s.lineTotal(p, count)), style: theme.textTheme.titleSmall),
          ]),
          Text('${money(s.unitPrice(p, count))} / ${p['unit'] ?? 'Unidad'}',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                step(Icons.remove, measured ? 'Editar cantidad' : 'Quitar unidad', () async {
                  if (measured) { await quantity(p); redraw(); } else { change(count - 1); }
                }),
                Flexible(child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(40, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 6)),
                  onPressed: () async { await quantity(p); redraw(); },
                  child: Text(qty(count), maxLines: 1),
                )),
                step(Icons.add, 'Añadir unidad', available ? () async {
                  if (measured) { await quantity(p); } else { addProductToCart(p); }
                  redraw();
                } : null),
              ]),
            ))),
            IconButton(tooltip: 'Eliminar producto', onPressed: () => change(0),
              color: colors.onSurfaceVariant, icon: const Icon(Icons.delete_outline, size: 20)),
          ]),
        ])),
      ]),
    );
  }

  /// Vacía la venta en curso junto con sus datos asociados.
  void _clearOrder() {
    cart.clear();
    variableProducts.clear();
    orderDiscount = 0;
    orderNote = '';
    activeQuote = null;
    refresh();
  }

  /// Contenido de la venta. El mismo panel se usa fijo en escritorio y como
  /// hoja en el celular ([sheetContext] indica que debe cerrarse al continuar).
  Widget _orderPanel({VoidCallback? onChange, BuildContext? sheetContext}) {
    final theme = Theme.of(context);
    void leave(Future<void> Function() next) {
      if (sheetContext != null) Navigator.pop(sheetContext);
      next();
    }
    final header = <Widget>[
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Venta actual', style: theme.textTheme.titleLarge),
            Text(cart.isEmpty ? 'Sin productos' : plural(cart.length, 'producto'),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ])),
          IconButton(
            tooltip: 'Vaciar carrito',
            onPressed: cart.isEmpty ? null : () async {
              if (await confirm('¿Vaciar carrito?',
                  detail: 'Se quitarán todos los productos.', action: 'Vaciar', danger: true)) {
                _clearOrder();
                onChange?.call();
              }
            },
            icon: const Icon(Icons.remove_shopping_cart_outlined),
          ),
          if (sheetContext != null) IconButton(tooltip: 'Cerrar',
            onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
        ]),
        if (activeQuote != null) const Padding(
          padding: EdgeInsets.only(top: 12),
          child: InfoNote('Viene de una cotización. Se cobran los precios actuales.')),
        const TicketDivider(),
    ];
    final footer = <Widget>[
        const SizedBox(height: 10),
        Pulse(value: total, strength: .03, child: RegisterDisplay(label: 'Total', cents: total)),
        const SizedBox(height: 10),
        ChargeButton(label: 'Cobrar', icon: Icons.payments_outlined,
          onPressed: cart.isEmpty ? null : () => leave(checkout)),
        const SizedBox(height: 8),
        ButtonGrid(minWidth: 116, children: [
          OutlinedButton(
            onPressed: cart.isEmpty ? null : () => leave(() => checkout(credit: true)),
            child: const Text('A crédito', maxLines: 1)),
          OutlinedButton(
            onPressed: cart.isEmpty ? null : () => leave(saveQuote),
            child: const Text('Cotizar', maxLines: 1)),
        ]),
    ];
    const empty = CajitaEmpty(icon: Icons.shopping_cart_outlined,
      title: 'Tu carrito está vacío', detail: 'Agrega un producto para comenzar.');
    Widget line(String code) => cartLine(code, () => onChange?.call());
    final codes = cart.keys.toList();
    return LayoutBuilder(builder: (_, box) {
      // Celular en horizontal o ventana baja: todo el panel se desplaza.
      if (box.maxHeight < 440) {
        return ListView(primary: false, children: [
          TicketCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ...header,
              if (codes.isEmpty) empty,
              for (final code in codes) line(code),
            ])),
          ...footer,
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: TicketCard(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...header,
        Expanded(
          child: codes.isEmpty
              ? empty
              : ListView.separated(
                  primary: false,
                  itemCount: codes.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => Appear(key: ValueKey(codes[i]), child: line(codes[i])),
                ),
        ),
          ]))),
        ...footer,
      ]);
    });
  }

  Future<void> _openOrderSheet() => showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: quickSheet,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    // Fondo de mostrador: la boleta blanca resalta encima.
    backgroundColor: colors.surfaceContainerHigh,
    builder: (_) => StatefulBuilder(builder: (ctx, update) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _orderPanel(sheetContext: ctx,
            onChange: () { if (ctx.mounted) update(() {}); }),
        ),
      ),
    )),
  );

  final _cartTarget = GlobalKey();

  /// Agrega el producto y, si entró al carrito, hace volar su foto.
  Future<void> _pickProduct(BuildContext card, Data p, List<Data> options, Data image) async {
    num units() => options.fold<num>(0, (sum, v) => sum + (cart[v['sku']] ?? 0));
    final box = card.findRenderObject();
    final from = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & Size(box.size.width, box.size.height * .55) : null;
    final before = units();
    await selectProduct(p);
    if (!mounted || from == null || units() <= before) return;
    flyToCart(context, from: from, target: _cartTarget, child: ProductArt(image, cacheWidth: 200));
  }

  /// Tarjeta de venta: una por producto, aunque tenga varias presentaciones.
  Widget _saleCard(Data p, List<Data> options) {
    final theme = Theme.of(context);
    final grouped = options.length > 1;
    final available = options.any(canAdd);
    final lowest = options.map((v) => s.unitPrice(v, 1)).reduce((a, b) => a < b ? a : b);
    final count = options.fold<num>(0, (sum, v) => sum + (cart[v['sku']] ?? 0));
    final image = options.firstWhere(
      (v) => '${v['image'] ?? ''}'.isNotEmpty, orElse: () => p);
    final variant = grouped ? '' : variantSummary(s, p);
    final soldOut = !available && count == 0;
    return Builder(builder: (card) => PressScale(child: Card(
      // En el carrito: la ficha se marca con el color y su canto.
      shape: count > 0 ? KeyShape(radius: AppRadius.lg, edge: colors.primaryFixedDim,
        side: BorderSide(color: colors.primaryFixed, width: 2)) : null,
      child: InkWell(
        // El movimiento ya marca el puntero; el gris manchaba la foto.
        hoverColor: Colors.transparent,
        onTap: available ? () => _pickProduct(card, p, options, image) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Opacity(opacity: soldOut ? .4 : 1, child: ProductArt(image)),
            )),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall),
                Text(
                  soldOut ? 'Sin stock disponible'
                      : grouped ? '${options.length} presentaciones'
                      : [if (variant.isNotEmpty) variant, 'Stock ${p['stock']} ${p['unit']}'].join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: soldOut ? colors.error : colors.onSurfaceVariant),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              const SizedBox(width: 4),
              Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Row(children: [
                  if (grouped) Text('Desde ', style: theme.textTheme.bodySmall),
                  Text(money(lowest), style: displayType(18, color: colors.onSurface, height: 1.2)),
                ]))),
              const SizedBox(width: 6),
              // El botón muestra cuántos van en el carrito.
              Pulse(value: count, strength: .22, child: IconButton(
                tooltip: grouped ? 'Elegir' : 'Añadir',
                onPressed: available ? () => _pickProduct(card, p, options, image) : null,
                style: IconButton.styleFrom(
                  fixedSize: const Size(44, 44),
                  padding: const EdgeInsets.only(bottom: 4),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: count > 0 ? colors.primaryFixed : colors.surface,
                  foregroundColor: count > 0 ? colors.onPrimaryFixed : colors.primary,
                  side: count > 0 ? BorderSide.none : BorderSide(color: colors.outlineVariant),
                  shape: KeyShape(edge: count > 0 ? colors.primaryFixedDim
                    : colors.outlineVariant),
                ),
                icon: count > 0
                    ? Padding(padding: const EdgeInsets.all(6), child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(qty(count), style: displayType(17, color: available
                          ? colors.onPrimaryFixed : colors.onSurface, height: 1.2))))
                    : Icon(grouped ? Icons.expand_more_rounded : Icons.add_rounded),
              )),
            ]),
          ]),
        ),
      ),
    )));
  }

  @override
  Widget salePage() {
    final matches = s
        .rows('products')
        .where(
          (p) =>
              p['archived'] != true &&
              (category == '' || p['category'] == category) &&
              (query.isEmpty || "${productDisplayName(p)} ${productCodes(p).join(' ')}"
                  .toLowerCase()
                  .contains(query)),
        )
        .toList();
    final families = <String, List<Data>>{};
    for (final p in s.rows('products')) {
      if (p['archived'] != true) families.putIfAbsent(productGroup(p), () => []).add(p);
    }
    final list = <Data>[];
    final seen = <String>{};
    for (final p in matches) {
      if (seen.add(productGroup(p))) list.add(p);
    }
    final noProducts = families.isEmpty;
    // Cuántos productos hay en cada categoría; las vacías no se muestran.
    final byCategory = <String, int>{'': families.length};
    for (final group in families.values) {
      for (final name in {for (final p in group) '${p['category'] ?? ''}'}) {
        if (name.isNotEmpty) byCategory.update(name, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return LayoutBuilder(
      builder: (_, box) {
        final wide = AppLayout.fits(box.maxWidth, 760);
        final gap = wide ? AppSpace.xl : AppSpace.lg;
        // Las tarjetas crecen con el tamaño de letra del sistema.
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final tools = <Widget>[
            Row(children: [
              Expanded(child: search('Buscar producto o código')),
              const SizedBox(width: 8),
              if (wide)
                OutlinedButton.icon(onPressed: variableSale,
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 19),
                  label: const Text('Venta variable'))
              else
                IconButton.outlined(tooltip: 'Venta variable', onPressed: variableSale,
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48),
                    side: BorderSide(color: colors.outlineVariant),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md))),
                  icon: const Icon(Icons.add_shopping_cart_rounded)),
            ]),
            const SizedBox(height: 8),
            FilterBar(
              options: [for (final name in {'', 'Sin categoría', ...s.names('categories')})
                if (name.isEmpty || name == category || byCategory.containsKey(name)) name],
              counts: byCategory,
              selected: category,
              labelOf: (name) => name.isEmpty ? 'Todos' : name,
              onSelected: (name) { category = name; refresh(); },
            ),
            const SizedBox(height: 8),
        ];
        final empty = CajitaEmpty(
                      icon: Icons.inventory_2_outlined,
                      title: noProducts ? 'Registra tu primer producto' : 'No encontramos productos',
                      detail: noProducts
                          ? 'Con el nombre, precio y stock ya puedes empezar a vender.'
                          : 'Prueba otra búsqueda o cambia de categoría.',
                      action: noProducts ? FilledButton.icon(
                        onPressed: () => editProduct(),
                        icon: const Icon(Icons.add), label: const Text('Nuevo producto')) : null,
                    );
        // Dos columnas desde 320 px; más a medida que hay espacio.
        final grid = SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 204,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 195 + 42 * textScale,
        );
        // Solo se construyen las fichas visibles, haya veinte productos o mil.
        Widget card(BuildContext _, int i) => Appear(
          key: ValueKey('$category#$i'), index: i,
          child: KeyedSubtree(key: ValueKey(list[i]['sku']),
            child: _saleCard(list[i], families[productGroup(list[i])]!)));
        // En celular también se desplaza el buscador: con el teclado abierto o
        // en horizontal, los productos conservan espacio.
        final selection = CustomScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: tools)),
            if (list.isEmpty)
              SliverToBoxAdapter(child: empty)
            else
              SliverPadding(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                sliver: SliverGrid.builder(
                  gridDelegate: grid, itemCount: list.length, itemBuilder: card),
              ),
          ],
        );
        if (wide) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Padding(
              padding: EdgeInsets.fromLTRB(gap, gap, gap, 0), child: selection)),
            Container(
              key: _cartTarget,
              width: box.maxWidth >= 1100 ? 400 : 344,
              color: colors.surfaceContainer,
              child: Material(type: MaterialType.transparency,
                child: Padding(padding: const EdgeInsets.all(AppSpace.lg), child: _orderPanel())),
            ),
          ]);
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(gap, AppSpace.sm, gap, AppSpace.sm),
          child: Column(children: [
            Expanded(child: selection),
            if (cart.isNotEmpty) Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Pulse(key: _cartTarget, value: total,
                child: CartBar(label: 'Ver carrito, ${plural(cart.length, 'producto')}',
                  cents: total, onTap: _openOrderSheet)),
            ),
          ]),
        );
      },
    );
  }

  /// Recoge los datos del cobro y delega el registro de la venta a la lógica de negocio.
  @override
  Future<void> checkout({bool credit = false}) async {
    if (cart.isEmpty || !await allowSale(context, s) || !mounted) return;
    final selectedLots = <String, List<Data>>{};
    for (final entry in cart.entries) {
      final p = s.product(entry.key);
      if (p == null || !tracksLots(p) || p['manualLots'] != 'Sí') continue;
      final selection = await selectLots(context, p, entry.value, sale: true);
      if (selection == null || !mounted) return;
      selectedLots[entry.key] = selection;
    }
    Data? committedSale;
    final screen = CheckoutScreen(
      shop: s, subtotal: total, discount: orderDiscount.clamp(0, total > 0 ? total - 1 : 0).toInt(),
      note: orderNote, credit: credit, saveCustomer: save,
      initialCustomer: s.rows('quotes').where((q) => q['id'] == activeQuote).firstOrNull?['customer']?.toString(),
      onComplete: (draft) => save(() {
        // El sencillo entra antes que la venta, en el mismo guardado.
        final fund = number(draft['changeFund']).round();
        if (fund > 0) s.cashMove(draft['box'], fund, 'Sencillo para vuelto', type: 'Ingreso');
        committedSale = s.sell(cart, draft['box'], draft['seller'], draft['customer'],
          Map<String,int>.from(draft['payments']), credit: credit, quoteId: activeQuote,
          discount: number(draft['discount']).round(), note: '${draft['note'] ?? ''}',
          variable: variableProducts, received: draft['received'], selectedLots: selectedLots,
          references: Map<String, String>.from(draft['references'] ?? const {}));
        // Pagó de más con Yape o Plin: entra lo recibido y sale el vuelto.
        final extra = Map<String, int>.from(draft['overpaid'] ?? const {});
        for (final e in extra.entries) {
          final note = 'Vuelto de la venta #${committedSale!['id']}';
          s.cashMove(draft['box'], e.value, note, method: e.key, type: 'Ingreso');
          s.cashMove(draft['box'], -e.value, note, type: 'Egreso');
          if (committedSale!['received'] == null) {
            committedSale!['received'] = number(committedSale!['payments'][e.key]).round() + e.value;
            committedSale!['change'] = e.value;
          }
        }
        if (draft['proof'] != null) {
          committedSale!['paymentPending'] = true;
          committedSale!['paymentProof'] = <String, dynamic>{'image': draft['proof']};
        }
      }),
      lines: [for (final e in cart.entries) {
        'name': productDisplayName(cartProduct(e.key)!), 'qty': e.value,
        'unit': cartProduct(e.key)!['unit'],
        'amount': s.lineTotal(cartProduct(e.key)!, e.value),
      }],
      ensureOpen: (box) async {
        if (!mounted) return false;
        if (s.session(box) == null) await shift(box);
        return mounted && s.session(box) != null;
      },
    );
    final result = AppLayout.desk(context)
      ? await showDialog<Data>(context: context, barrierDismissible: false,
          builder: (ctx) => Dialog(clipBehavior: Clip.antiAlias,
            child: SizedBox(width: 1160, height: MediaQuery.sizeOf(ctx).height * .92, child: screen)))
      : await Navigator.of(context).push<Data>(MaterialPageRoute(builder: (_) => screen));
    if (result == null || !mounted) return;
    orderDiscount = result['discount']; orderNote = result['note'];
    if (result['quote'] == true) { await saveQuote(customer: result['customer'] as String); return; }
    final sale = committedSale;
    if (sale != null && mounted) {
      Sounds.play(AppSound.sale);
      _clearOrder(); go(1);
      final printer = Map<String,dynamic>.from(s.data['printer']);
      if (!credit && printer['auto'] == 'Sí' &&
          (AppFeatures.pdfAvailable || PrinterService.usesBluetooth(printer))) {
        await run(() => ticket(sale, printer));
      }
      if (mounted) await showSaleReceipt(context, sale: credit ? {...sale, 'creditTemplate': s.data['creditTemplate']} : sale, printer: printer, completed: true, phone: contactPhone(s, sale['customer']));
    }
  }
}

class _QuantityPanel extends StatefulWidget {
  final Data product; final num current; final List<String>? measure; final Shop shop;
  const _QuantityPanel({required this.product,required this.current,required this.measure,required this.shop});
  @override State<_QuantityPanel> createState()=>_QuantityPanelState();
}
class _QuantityPanelState extends State<_QuantityPanel> {
  late final controller=TextEditingController(text:qty(widget.current));
  bool alternate=false;
  double get factor => !alternate ? 1 : (['g','ml'].contains(widget.measure?.first)?1000:widget.measure?.first == 'm' ? 0.01 : 0.001);
  num get amount=>number(controller.text)*factor;
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final p=widget.product; final valid=amount>0 && (widget.measure!=null || amount==amount.round() || p['variable']==true) && stockAvailable(p,amount) && (amount*1000-(amount*1000).round()).abs()<.00001;
    return Padding(padding:const EdgeInsets.fromLTRB(24,20,24,24),child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(productDisplayName(p),style:Theme.of(context).textTheme.headlineSmall),Text('${money(widget.shop.unitPrice(p,amount))} / ${p['unit']} · Stock ${p['stock']}'),const SizedBox(height:16),
      if(widget.measure!=null) SegmentedButton<bool>(showSelectedIcon:false,segments:[ButtonSegment(value:false,label:Text(widget.measure!.first)),ButtonSegment(value:true,label:Text(widget.measure!.last))],selected:{alternate},onSelectionChanged:(v){final old=amount;setState((){alternate=v.first;controller.text=qty(old/factor);});}),
      const SizedBox(height:12),TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:quantityInput,decoration:const InputDecoration(labelText:'Cantidad'),onChanged:(_)=>setState((){})),
      if(widget.measure!=null) Wrap(spacing:8,runSpacing:8,children:[for(final n in [.1,.25,.5,1.0]) ActionChip(label:Text('${qty(n)} ${widget.measure!.first}'),onPressed:()=>setState(()=>controller.text=qty(n/factor)))]),
      const SizedBox(height:16),Text(money(widget.shop.lineTotal(p,amount)),style:Theme.of(context).textTheme.headlineMedium),if(!valid) const Text('Revisa cantidad y existencias'),const SizedBox(height:12),FilledButton(onPressed:valid?()=>Navigator.pop(context,amount):null,child:const Text('Actualizar carrito')),
      TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancelar')),
    ])));
  }
}

