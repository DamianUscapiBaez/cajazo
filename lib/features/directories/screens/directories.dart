// GUÍA DE MANTENIMIENTO: Interfaz del módulo directories. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Categorías, unidades y directorios comerciales.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:pos_pro/services/share/whatsapp.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/directory_labels.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/crud_scaffold.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

import '../repositories/contact_repository.dart';
import '../widgets/quick_client_sheet.dart';

mixin DirectoriesModule on WorkspaceState {
  @override
  List<F> fields(String k) => [
    nameField,
    if (k == 'subcategories')
      F('parent', 'Categoría principal', options: s.names('categories')),
    if (k == 'staff') ...[
      const F(
        'role',
        'Rol',
        options: ['Vendedor', 'Administrador', 'Cajero', 'Almacén'],
      ),
      if (s.names('boxes').length > 1)
        F('box', 'Caja habitual', options: ['Todas', ...s.names('boxes')]),
      const F('email', 'Correo', type: 'email', optional: true),
      stateField,
    ],
    if (k == 'payments') ...[
      const F(
        'image',
        'QR / imagen del medio de pago',
        type: 'imageSimple',
        optional: true,
      ),
      const F(
        'kind',
        'Tipo',
        options: ['Digital', 'Efectivo', 'Tarjeta', 'Transferencia', 'Otro'],
      ),
      stateField,
    ],
    if (![
      'categories',
      'subcategories',
      'units',
      'variantTypes',
      'productColors',
    ].contains(k))
      noteField,
  ];

  /// Comprueba restricciones de edición o eliminación en los directorios.
  @override
  String? blocked(String k, Data? old) {
    if (old == null) return null;
    if (k == 'customers' &&
        (s.rows('sales').any((v) => v['customer'] == old['name']) ||
            s.rows('quotes').any((v) => v['customer'] == old['name']))) {
      return 'Este cliente tiene ventas históricas';
    }
    if (['variantTypes', 'productColors'].contains(k) &&
        s
            .rows('products')
            .any(
              (p) =>
                  k == 'variantTypes' ? productAttributes(p).containsKey(old['name']) : p['color'] == old['name'],
            ))
      return 'Hay productos asociados';
    if (['categories', 'brands'].contains(k) &&
        s
            .rows('products')
            .any(
              (p) => p[k == 'brands' ? 'brand' : 'category'] == old['name'],
            )) {
      return 'Hay productos asociados';
    }
    return null;
  }

  @override
  Future<void> edit(String k, [Data? old]) async {
    if (k == 'customers' || k == 'suppliers') {
      await showQuickClientSheet(context, ContactRepository(s, save),
        collection: k, old: old, quick: false);
      if (mounted) refresh();
      return;
    }
    final d = await form(
      labels[k]!,
      fields(k),
      initial: old,
      check: (v) {
        if (s
            .rows(k)
            .any(
              (p) =>
                  p != old &&
                  p['name'].toString().toLowerCase() ==
                      v['name'].toString().toLowerCase(),
            )) {
          return 'Nombre repetido';
        }
        if ([
          'Sin dividir',
          'Todas',
          'Público general',
          'Sin categoría',
          'Sin subcategoría',
        ].contains(v['name'])) {
          return 'Nombre reservado';
        }
        if (v['status'] == 'Inactivo' &&
            !s.rows(k).any((e) => e != old && e['status'] == 'Activo')) {
          return 'Mantén una opción activa';
        }
        return null;
      },
    );
    if (d == null) return;
    final ok = await save(() {
      if (old == null) {
        s.rows(k).add(d);
      } else {
        if (k == 'categories') {
          for (final sub in s.rows('subcategories')) {
            if (sub['parent'] == old['name']) sub['parent'] = d['name'];
          }
        }
        if (k == 'subcategories') {
          for (final p in s.rows('products')) {
            if (p['subcategory'] == old['name']) {
              p['subcategory'] = d['name'];
              p['category'] = d['parent'];
            }
          }
        }
        if ([
          'brands',
          'categories',
          'variantTypes',
          'productColors',
        ].contains(k)) {
          final field = {
            'brands': 'brand',
            'categories': 'category',
            'variantTypes': 'variantType',
            'productColors': 'color',
          }[k]!;
          for (final p in s.rows('products')) {
            if (k == 'variantTypes') {
              final attributes = productAttributes(p);
              if (attributes.containsKey(old['name'])) {
                attributes['${d['name']}'] = attributes.remove(old['name'])!;
                p.addAll(attributeChanges(attributes));
              }
            } else if (p[field] == old['name']) {
              p[field] = d['name'];
            }
          }
        }
        old.addAll(d);
      }
    });
    if (ok) toast('${old == null ? 'Se creó' : 'Se actualizó'} ${d['name']}');
  }

  String customerFilter = 'Todos';
  List<Data> pendingQuotes(Data c) => s
      .rows('quotes')
      .where((q) => q['customer'] == c['name'] && q['status'] == 'Pendiente')
      .toList();
  List<Data> pendingSales(Data c) => s
      .rows('sales')
      .where((q) => q['customer'] == c['name'] && number(q['balance']) > 0)
      .toList();
  bool customerMatches(Data c) => switch (customerFilter) {
    'Cotizaciones' => pendingQuotes(c).isNotEmpty,
    'Con deuda' => pendingSales(c).isNotEmpty,
    'Al día' => pendingSales(c).isEmpty,
    _ => true,
  };

  Future<void> customerDetail(Data c) async {
    final sales = pendingSales(c), quotes = pendingQuotes(c);
    final phone = '${c['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9+]'), '');
    final digits = phone.replaceAll('+', '');
    final whatsapp = digits.length == 9 ? '51$digits' : digits;
    Future<void> contact(Uri uri) async {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        toast('No se pudo abrir el contacto');
    }

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text('${c['name']}')),
          body: SafeArea(child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              panel([
                section('Contacto'),
                Text([c['phone'], c['email']].where((v) => '${v ?? ''}'.isNotEmpty).join(' · ').isEmpty
                    ? 'Sin datos de contacto'
                    : [c['phone'], c['email']].where((v) => '${v ?? ''}'.isNotEmpty).join(' · ')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: phone.isEmpty
                          ? null
                          : () => run(
                              () => contact(Uri(scheme: 'tel', path: phone)),
                            ),
                      icon: const Icon(Icons.call),
                      label: const Text('Llamar'),
                    ),
                    OutlinedButton.icon(
                      onPressed: digits.isEmpty
                          ? null
                          : () => run(
                              () => contact(Uri.https('wa.me', '/$whatsapp')),
                            ),
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp'),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        edit('customers', c);
                      },
                      child: const Text('Editar'),
                    ),
                  ],
                ),
              ]),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.picture_as_pdf),
                  title: const Text('Estado de crédito'),
                  subtitle: Text(
                    money(
                      sales.fold<num>(0, (a, v) => a + number(v['balance'])),
                    ),
                  ),
                  onTap: !AppFeatures.pdfAvailable ? null : () => run(
                    () => customerStatementPdf(
                      s.data['company'] as Data,
                      c,
                      sales,
                    ),
                  ),
                ),
              ),
              if (quotes.isNotEmpty) section('Cotizaciones pendientes'),
              for (final q in quotes)
                Card(
                  child: ListTile(
                    title: Text(money(number(q['total']))),
                    subtitle: Text('Cotización del ${displayStamp(q['at'])}'),
                    onTap: !AppFeatures.pdfAvailable ? null : () => run(() => quotePdf(q)),
                  ),
                ),
              section('Saldos pendientes'),
              for (final v in sales)
                Card(
                  child: ListTile(
                    title: Text("Venta #${v['id']}"),
                    subtitle: Text(displayStamp(v['at'])),
                    trailing: Text(money(number(v['balance'])),
                      style: Theme.of(ctx).textTheme.titleSmall),
                  ),
                ),
              if (sales.isEmpty) const InfoNote('Este cliente está al día.'),
            ],
          )))),
        ),
      ),
    );
  }

  /// Pedido con lo que está por acabarse y se le compró a este proveedor.
  Future<void> _orderFrom(Data row) => run(() async {
    final low = lowStockFrom(s, row['name']);
    if (low.isEmpty) {
      toast('No hay productos con stock bajo comprados a ${row['name']}');
    } else if (!await openWhatsapp(orderMessage(s.data['company'], row['name'], low), whatsappNumber(row['phone']))) {
      toast('No se pudo abrir WhatsApp');
    }
  });

  Widget contactDirectory(String k) {
    final repo = ContactRepository(s, save);
    final isCustomer = k == 'customers';
    final found = repo.rows(k).where((r) =>
      ['name','phone','email','document','address'].map((key) => r[key] ?? '').join(' ').toLowerCase().contains(query)).toList();
    // Un recorrido por ventas y cotizaciones; no uno por cada cliente.
    final owing = !isCustomer ? const <String>{} : {
      for (final v in s.rows('sales')) if (number(v['balance']) > 0) '${v['customer']}'};
    final quoting = !isCustomer ? const <String>{} : {
      for (final q in s.rows('quotes')) if (q['status'] == 'Pendiente') '${q['customer']}'};
    bool belongs(Data r, String filter) => switch (filter) {
      'Cotizaciones' => quoting.contains('${r['name']}'),
      'Con deuda' => owing.contains('${r['name']}'),
      'Al día' => !owing.contains('${r['name']}'),
      _ => true,
    };
    final rows = !isCustomer ? found
        : found.where((r) => belongs(r, customerFilter)).toList();
    final icon = isCustomer ? Icons.people_outline : Icons.local_shipping_outlined;
    Widget states(Data row) => Wrap(spacing: 6, runSpacing: 4, children: [
                StatusPill(pendingSales(row).isEmpty ? 'Al día' : 'Con deuda',
                  tone: pendingSales(row).isEmpty ? StatusTone.success : StatusTone.warning),
                if (pendingQuotes(row).isNotEmpty)
                  StatusPill(plural(pendingQuotes(row).length, 'cotización', 'cotizaciones')),
              ]);
    Widget menu(Data row) => PopupMenuButton<String>(enabled: !busy,
              onSelected: (action) async {
                if (action == 'edit') { await edit(k, row); return; }
                if (action == 'order') { await _orderFrom(row); return; }
                if (isCustomer && repo.hasHistory(row)) { toast('El cliente tiene movimientos históricos.'); return; }
                final name = '${row['name']}';
                if (await confirm('¿Eliminar $name?', detail: 'Esta acción no se puede deshacer.',
                      action: 'Eliminar', danger: true) && mounted &&
                    await repo.remove(k, row)) {
                  toast('Se eliminó $name');
                }
              },
              itemBuilder: (_) => [
                if (!isCustomer) const PopupMenuItem(value: 'order', child: Text('Pedir por WhatsApp')),
                const PopupMenuItem(value: 'edit', child: Text('Editar')),
                const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
              ]);
    return CrudScaffold(
      header: CrudHeader(title: labels[k]!, hint: 'Buscar nombre o contacto',
        createLabel: isCustomer ? 'Nuevo cliente' : 'Nuevo proveedor', icon: icon,
        count: repo.rows(k).length, onCreate: busy ? null : () => edit(k),
        onSearch: (value) { query = value.trim().toLowerCase(); productLimit = 12; refresh(); },
        filters: !isCustomer ? null : FilterBar(
          options: const ['Todos', 'Con deuda', 'Al día', 'Cotizaciones'],
          selected: customerFilter,
          counts: {for (final f in ['Todos', 'Con deuda', 'Al día', 'Cotizaciones'])
            f: found.where((r) => belongs(r, f)).length},
          tones: const {'Con deuda': StatusTone.warning, 'Al día': StatusTone.success,
            'Cotizaciones': StatusTone.info},
          onSelected: (f) { customerFilter = f; productLimit = 12; refresh(); },
        )),
      children: [
        if (rows.isEmpty) Card(child: CajitaEmpty(icon: icon, title: 'No hay registros para mostrar',
          detail: 'Cambia la búsqueda o agrega un contacto.')),
        if (rows.isNotEmpty) RecordTable(
          columns: [
            const RecordColumn('Nombre', flex: 4),
            const RecordColumn('Teléfono'),
            const RecordColumn('Correo', flex: 3),
            const RecordColumn('Documento'),
            if (isCustomer) ...const [
              RecordColumn('Debe', end: true), RecordColumn('Estado', flex: 4),
            ] else const RecordColumn('Dirección', flex: 3),
            const RecordColumn('', width: 48, end: true),
          ],
          compactLayout: (items) => tiles(items, max: 2, min: 320),
          count: rows.length,
          resetKey: '$k|$query|$customerFilter',
          row: (i) {
            final row = rows[i];
            return RecordRow(
            onTap: busy ? null : () => isCustomer ? customerDetail(row) : edit(k, row),
            cells: () => [
              CellText('${row['name']}', strong: true),
              for (final key in ['phone', 'email', 'document'])
                CellText('${row[key] ?? ''}'.isEmpty ? '—' : '${row[key]}', muted: true),
              if (isCustomer) ...[
                CellText(money(pendingSales(row).fold<num>(0, (sum, v) => sum + number(v['balance']))), strong: true),
                states(row),
              ] else CellText('${row['address'] ?? ''}'.isEmpty ? '—' : '${row['address']}', muted: true),
              menu(row),
            ],
            compact: () => Card(child: ListTile(
            leading: ToneIcon(icon, tone: IconTone.violet),
            title: Text('${row['name']}', style: Theme.of(context).textTheme.titleMedium),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([row['phone'], row['email'], row['document']].where((v) => v != null && '$v'.isNotEmpty).join(' · '),
                maxLines: 2, overflow: TextOverflow.ellipsis),
              if (isCustomer) states(row),
            ]),
            onTap: busy ? null : () => isCustomer ? customerDetail(row) : edit(k, row),
            trailing: menu(row),
          )),
          );
          },
        ),
      ],
    );
  }

  @override
  Widget directory(String k, {bool inline = false}) {
    if (!inline && (k == 'customers' || k == 'suppliers')) return contactDirectory(k);
    final items = <Widget>[
      if (!inline) search('Buscar en ${labels[k]}'),
      if (k == 'customers' && !inline)
        FilterBar(
          options: const ['Todos', 'Con deuda', 'Al día', 'Cotizaciones'],
          selected: customerFilter,
          onSelected: (f) { customerFilter = f; refresh(); },
        ),
      // Dos columnas en tablet, web y escritorio.
      tiles([
      for (final row in s.rows(k))
        if ((inline || row.values.join(' ').toLowerCase().contains(query)) &&
            (k != 'customers' || customerMatches(row)))
          Card(
            child: ListTile(
              title: Text(row['name']),
              leading: k == 'payments'
                  ? ((row['image'] ?? '') != ''
                        ? photo(row, size: 46)
                        : ToneIcon(switch (row['kind']) {
                            'Efectivo' => Icons.payments_outlined,
                            'Tarjeta' => Icons.credit_card_outlined,
                            'Transferencia' => Icons.account_balance_outlined,
                            _ => Icons.qr_code_2,
                          }))
                  : ToneIcon(switch (k) {
                      'categories' ||
                      'subcategories' => Icons.category_outlined,
                      'customers' || 'staff' => Icons.person_outline,
                      'suppliers' => Icons.local_shipping_outlined,
                      _ => Icons.sell_outlined,
                    }),
              subtitle: Text(
                row.entries
                    .where(
                      (e) =>
                          !e.key.startsWith('_') &&
                          e.key != 'name' &&
                          e.key != 'image' &&
                          e.key != 'originalImage' &&
                          e.value != '',
                    )
                    .map((e) => e.value)
                    .join(' · '),
              ),
              onTap: () =>
                  k == 'customers' ? customerDetail(row) : edit(k, row),
              trailing: IconButton(
                tooltip: 'Eliminar',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final issue = blocked(k, row);
                  if (issue != null) {
                    toast(issue);
                    return;
                  }
                  if (!['customers', 'suppliers'].contains(k) &&
                      !s
                          .rows(k)
                          .any((e) => e != row && e['status'] != 'Inactivo')) {
                    toast('Conserva al menos una opción activa');
                    return;
                  }
                  final name = '${row['name']}';
                  if (await confirm('¿Eliminar $name?', detail: 'Esta acción no se puede deshacer.',
                        action: 'Eliminar', danger: true) &&
                      await save(() => s.rows(k).remove(row))) {
                    toast('Se eliminó $name');
                  }
                },
              ),
            ),
          ),
      ], max: 4, min: 340),
    ];
    final button = action('Agregar', Icons.add, () => edit(k));
    return inline
        ? stack([...items, button])
        : sheet(labels[k]!, items, button: button,
            detail: k == 'staff' ? 'Personas que registran ventas en este equipo' : null);
  }
}
