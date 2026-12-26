// GUÍA DE MANTENIMIENTO: Interfaz del módulo catalog. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

/// Pantalla pública independiente del panel administrativo.
class PublicCatalog extends StatefulWidget {
  final String id;
  const PublicCatalog({super.key, required this.id});
  @override
  State<PublicCatalog> createState() => _PublicCatalogState();
}

class _PublicCatalogState extends State<PublicCatalog> {
  late Future<dynamic> data = load();
  String query = '', category = '';
  int visible = 24;
  final cart = <int, int>{};

  Future<dynamic> load() async {
    if (cloud == null || !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(widget.id)) {
      return null;
    }
    return cloud!.rpc('read_pos_catalog', params: {'p_id': widget.id});
  }

  static int _price(Map p) => number(p['price']).round();
  int _total(List<Map> products) => cart.entries.fold<int>(
    0, (sum, e) => sum + _price(products[e.key]) * e.value);
  int get _units => cart.values.fold<int>(0, (a, b) => a + b);

  void _change(int key, int delta) => setState(() {
    final next = (cart[key] ?? 0) + delta;
    if (next <= 0) {
      cart.remove(key);
    } else {
      cart[key] = next;
    }
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: data,
    builder: (_, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (state.hasError) {
        return Scaffold(body: CajazoEmpty(
          icon: Icons.wifi_off_rounded,
          title: 'No pudimos cargar el catálogo',
          detail: 'Revisa tu conexión e inténtalo otra vez.',
          action: FilledButton.icon(
            onPressed: () => setState(() => data = load()),
            icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
        ));
      }
      if (state.data is! Map) {
        return const Scaffold(body: CajazoEmpty(
          icon: Icons.storefront_outlined,
          title: 'Catálogo no disponible',
          detail: 'El negocio lo retiró o el enlace cambió. Pídele el enlace actual.',
        ));
      }
      return _store(Map<String, dynamic>.from(state.data as Map));
    },
  );

  Widget _store(Data d) {
    final products = (d['products'] as List? ?? const []).cast<Map>();
    final categories = {
      for (final p in products)
        if ('${p['category'] ?? ''}'.isNotEmpty) '${p['category']}',
    }.toList()..sort();
    final groups = <String, List<MapEntry<int, Map>>>{};
    for (final e in products.asMap().entries) {
      final p = e.value;
      if (category.isNotEmpty && p['category'] != category) continue;
      if (!'${p['name']} ${p['category']}'.toLowerCase().contains(query)) continue;
      groups.putIfAbsent('${p['group'] ?? e.key}', () => []).add(e);
    }
    final cards = groups.values.toList();
    final tagline = '${d['tagline'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: Text('${d['name'] ?? 'Catálogo'}')),
      body: SafeArea(child: sheet('Catálogo de productos', [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search), hintText: 'Buscar producto'),
          onChanged: (v) => setState(() {
            query = v.trim().toLowerCase();
            visible = 24;
          }),
        ),
        if (categories.length > 1) FilterBar(
          options: ['', ...categories],
          selected: category,
          labelOf: (v) => v.isEmpty ? 'Todo' : v,
          onSelected: (v) => setState(() { category = v; visible = 24; }),
        ),
        if (cards.isEmpty) const Card(child: CajazoEmpty(
          icon: Icons.search_off_rounded, title: 'No encontramos productos',
          detail: 'Prueba con otra palabra o categoría.')),
        tiles([for (final group in cards.take(visible)) _product(group)], max: 5, min: 140),
        showMore(cards.length, visible, () => setState(() => visible += 24)),
      ], showTitle: true, detail: tagline.isEmpty ? null : tagline)),
      bottomNavigationBar: cart.isEmpty ? null : Material(
        color: Theme.of(context).colorScheme.surface,
        shape: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        child: SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.all(12),
          child: Center(heightFactor: 1, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: CartBar(label: 'Ver pedido, ${plural(_units, 'producto')}',
              cents: _total(products), onTap: () => _openOrder(d, products)),
          )),
        )),
      ),
    );
  }

  Widget _product(List<MapEntry<int, Map>> group) {
    final theme = Theme.of(context);
    final many = group.length > 1;
    final first = group.first.value;
    final lowest = group.map((e) => _price(e.value)).reduce((a, b) => a < b ? a : b);
    final count = group.fold<int>(0, (a, e) => a + (cart[e.key] ?? 0));
    return Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AspectRatio(aspectRatio: 1.15,
        child: ProductArt(Map<String, dynamic>.from(first))),
      Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Dos líneas reservadas: las tarjetas de una fila quedan alineadas.
          Text('${many ? first['groupName'] ?? first['name'] : first['name']}\n',
            maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text('${many ? 'Desde ' : ''}${money(lowest)}',
              style: displayType(18, color: theme.colorScheme.onSurface, height: 1.2))),
          const SizedBox(height: 10),
          if (!many && count > 0)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              IconButton.outlined(tooltip: 'Quitar uno', icon: const Icon(Icons.remove),
                onPressed: () => _change(group.first.key, -1)),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                child: Text('$count', style: theme.textTheme.titleMedium))),
              IconButton.filled(tooltip: 'Añadir uno', icon: const Icon(Icons.add),
                onPressed: () => _change(group.first.key, 1)),
            ])
          else
            OutlinedButton(
              onPressed: () => many ? _choose(group) : _change(group.first.key, 1),
              child: Text(!many ? 'Añadir' : count > 0 ? 'Elegir ($count)' : 'Elegir'),
            ),
        ],
      )),
    ]));
  }

  Future<void> _choose(List<MapEntry<int, Map>> group) async {
    final key = await showDialog<int>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('Selecciona una presentación'),
      children: [for (final e in group) ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text('${e.value['name']}'),
        trailing: Text(money(_price(e.value))),
        onTap: () => Navigator.pop(ctx, e.key),
      )],
    ));
    if (key != null && mounted) _change(key, 1);
  }

  Future<void> _openOrder(Data d, List<Map> products) => adaptiveModal<void>(
    context,
    StatefulBuilder(builder: (ctx, update) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Tu pedido', style: Theme.of(ctx).textTheme.titleLarge)),
            IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 8),
          for (final e in cart.entries.toList()) Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${products[e.key]['name']}'),
              Text(money(_price(products[e.key]) * e.value),
                style: Theme.of(ctx).textTheme.bodySmall),
            ])),
            IconButton(tooltip: 'Quitar uno', icon: const Icon(Icons.remove_circle_outline),
              onPressed: () {
                _change(e.key, -1);
                if (cart.isEmpty) { Navigator.pop(ctx); } else { update(() {}); }
              }),
            Text('${e.value}'),
            IconButton(tooltip: 'Añadir uno', icon: const Icon(Icons.add_circle_outline),
              onPressed: () { _change(e.key, 1); update(() {}); }),
          ]),
          const Divider(),
          Row(children: [
            const Expanded(child: Text('Total estimado')),
            Text(money(_total(products)), style: Theme.of(ctx).textTheme.titleLarge),
          ]),
          const SizedBox(height: 12),
          const InfoNote('El negocio confirmará disponibilidad, entrega y pago.'),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _send(d, products),
            icon: const Icon(Icons.send_rounded, size: 19),
            label: const Text('Enviar por WhatsApp')),
          TextButton(
            onPressed: () { setState(cart.clear); Navigator.pop(ctx); },
            child: const Text('Vaciar pedido')),
        ]),
    )),
  );

  Future<void> _send(Data d, List<Map> products) async {
    void notify(String text) {
      if (mounted) {
        showNotice(context, text);
      }
    }
    var phone = '${d['whatsapp'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.length == 9) phone = '51$phone';
    if (phone.length < 10) {
      notify('Este negocio aún no configuró su WhatsApp.');
      return;
    }
    final message = [
      'Hola, quiero hacer este pedido:',
      for (final e in cart.entries)
        '• ${e.value} × ${products[e.key]['name']} — ${money(_price(products[e.key]) * e.value)}',
      'Total estimado: ${money(_total(products))}',
    ].join('\n');
    try {
      final opened = await launchUrl(Uri.https('wa.me', '/$phone', {'text': message}),
        mode: LaunchMode.externalApplication);
      if (!opened) notify('No se pudo abrir WhatsApp.');
    } catch (_) {
      notify('No se pudo abrir WhatsApp.');
    }
  }
}
