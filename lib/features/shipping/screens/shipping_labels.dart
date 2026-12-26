// GUÍA DE MANTENIMIENTO: Interfaz del módulo shipping. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajazo | Captura de datos e historial de rótulos de envío.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/document_preview.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';

/// Captura de datos e historial de rótulos de envío.
mixin ShippingLabelsModule on WorkspaceState {
  bool _shippingHistory = false;

  /// Visor del rótulo; «Cambiar formato» actualiza solo este rótulo.
  Future<void> _previewShipping(Data record) async {
    if (!mounted || !AppFeatures.pdfAvailable) return;
    var current = record;
    var version = 0;
    Widget viewer(BuildContext ctx) => StatefulBuilder(builder: (ctx, update) => DocumentPreview(
      key: ValueKey(version),
      generate: () => shippingLabelPdf(current),
      filename: shippingLabelFile(current),
      options: TextButton.icon(
        icon: const Icon(Icons.tune_rounded), label: const Text('Cambiar formato'),
        onPressed: () async {
          final chosen = await _chooseLabelFormat(ctx, current, 'Aplicar formato');
          if (chosen == null || !mounted) return;
          Data find() => s.rows('shippingLabels').firstWhere((v) => v['id'] == record['id']);
          if (!await save(() => find().addAll(chosen)) || !ctx.mounted) return;
          update(() { current = find(); version++; });
        }),
    ));
    final title = 'Rótulo ${shippingLabelCode(record)}';
    if (AppLayout.desk(context)) {
      await showDialog<void>(context: context, builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 760, height: MediaQuery.sizeOf(ctx).height * .9,
          child: Column(children: [
            ListTile(title: Text(title), subtitle: Text('${record['recipient'] ?? ''}'),
              trailing: IconButton(tooltip: 'Cerrar', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
            Expanded(child: viewer(ctx)),
          ])),
      ));
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: viewer(ctx),
      )));
    }
  }

  Future<Data?> _chooseLabelFormat(BuildContext ctx, Data current, String action) =>
    adaptiveModal<Data>(ctx, _LabelSettings(initial: current, action: action), maxWidth: 600);

  /// Preferencias para los próximos rótulos; el historial conserva las suyas.
  Future<void> configureShippingLabels() async {
    final result = await _chooseLabelFormat(context, shippingLabelPreferences(s.data), 'Guardar configuración');
    if (result == null || !mounted) return;
    if (await save(() => s.data['shippingLabelSettings'] =
        shippingLabelPreferences({'shippingLabelSettings': result}))) {
      toast('Se guardó el formato de los próximos rótulos');
    }
  }

  /// Solicita los datos del envío y prepara el registro del rótulo.
  @override
  Future<void> newShippingLabel() async {
    if (busy || !mounted) return;
    final company = s.data['company'] as Data;
    final d = await Navigator.of(context).push<Data>(MaterialPageRoute<Data>(builder: (_) => _ShippingForm(initial: {
      ...shippingLabelPreferences(s.data),
      'sender': company['name'], 'senderPhone': company['phone'],
      'packages': '1', 'freight': 'Por cobrar', 'fragile': 'No',
      'delivery': 'Agencia',
    }, onSave: (draft) async {
      final record = <String, dynamic>{...draft, 'id': 'ENV-${uid()}',
        'code': nextShippingCode(s.rows('shippingLabels')), 'at': stamp()};
      if (record['delivery'] != 'Agencia') record.remove('agency');
      final ok = await save(() => s.rows('shippingLabels').insert(0, record));
      return ok ? record : null;
    })));
    if (d == null || !mounted) return;
    _shippingHistory = true;
    query = '';
    refresh();
    toast('Se guardó el rótulo ${d['code']} de ${d['recipient']}');
  }

  /// Ver, descargar, imprimir y compartir: iguales en celular y escritorio.
  List<(IconData, String, VoidCallback?)> _labelActions(Data r) {
    final ready = AppFeatures.pdfAvailable;
    return [
      (Icons.visibility_outlined, 'Ver', ready ? () => _previewShipping(r) : null),
      (Icons.download_outlined, 'Descargar', ready ? () => run(() async {
        if (await downloadPdf(await shippingLabelPdf(r), shippingLabelFile(r))) {
          toast('Se guardó ${shippingLabelFile(r)}');
        }
      }) : null),
      (Icons.print_outlined, 'Imprimir', ready ? () => run(() => printShippingLabel(r)) : null),
      (Icons.share_outlined, 'Compartir', ready ? () => run(() => shareShippingLabel(r)) : null),
    ];
  }

  @override
  Widget shippingLabelsPage() {
    final preferences = shippingLabelPreferences(s.data);
    final all = s.rows('shippingLabels');
    final filtered = all.where((v) =>
        v.values.join(' ').toLowerCase().contains(query)).toList();
    final theme = Theme.of(context);
    final empty = Card(child: CajazoEmpty(
      icon: Icons.receipt_long_outlined,
      title: all.isEmpty ? 'Aún no hay rótulos' : 'Sin coincidencias',
      detail: all.isEmpty ? 'Crea tu primer rótulo para verlo aquí.'
          : 'Prueba con otro destinatario o ciudad.',
    ));
    if (AppLayout.desk(context, 1180)) {
      return sheet('Rótulos de envío', [
        PageTools(search: search('Buscar destinatario, ciudad o código'),
          note: plural(all.length, 'rótulo'), actions: [
            OutlinedButton.icon(onPressed: configureShippingLabels,
              icon: const Icon(Icons.tune_rounded, size: 19), label: const Text('Configurar')),
            action('Nuevo rótulo', Icons.add_rounded, newShippingLabel),
          ]),
        if (filtered.isEmpty) empty else RecordTable(
          columns: const [
            RecordColumn('Destinatario', flex: 4), RecordColumn('Ciudad', flex: 3),
            RecordColumn('Entrega', flex: 3), RecordColumn('Código', flex: 3),
            RecordColumn('Fecha', flex: 3), RecordColumn('', width: 200, end: true),
          ],
          count: filtered.length,
          resetKey: query,
          row: (i) {
            final r = filtered[i];
            return RecordRow(
            onTap: AppFeatures.pdfAvailable ? () => _previewShipping(r) : null,
            compact: () => ListTile(title: Text('${r['recipient'] ?? ''}'),
              onTap: AppFeatures.pdfAvailable ? () => _previewShipping(r) : null),
            cells: () => [
              CellText('${r['recipient'] ?? ''}', strong: true),
              CellText('${r['city'] ?? ''}'), CellText('${r['delivery'] ?? ''}', muted: true),
              CellText(shippingLabelCode(r), muted: true), CellText(displayStamp(r['at']), muted: true),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                for (final (icon, label, run) in _labelActions(r))
                  IconButton(tooltip: label, onPressed: run, icon: Icon(icon, size: 20)),
              ]),
            ],
          );
          },
        ),
      ]);
    }
    return sheet('Rótulos de envío', [
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, icon: Icon(Icons.add_box_outlined), label: Text('Nuevo rótulo')),
          ButtonSegment(value: true, icon: Icon(Icons.history), label: Text('Historial')),
        ],
        selected: {_shippingHistory},
        onSelectionChanged: (value) {
          _shippingHistory = value.first;
          query = '';
          productLimit = 12;
          refresh();
        },
      ),
      if (!_shippingHistory) ...[
        panel([
          const CajazoIntro(icon: Icons.local_shipping_outlined,
            title: 'Preparar un envío', detail: 'Registra remitente, destinatario y paquete.', tone: IconTone.aqua),
          action('Nuevo rótulo', Icons.add_rounded, newShippingLabel),
          ListTile(contentPadding: EdgeInsets.zero,
            leading: const ToneIcon(Icons.tune_rounded),
            title: const Text('Configuración de rótulos'),
            subtitle: Text(_labelSummary(preferences)),
            trailing: const Icon(Icons.chevron_right), onTap: configureShippingLabels),
        ]),
      ] else ...[
      section('Historial de rótulos'),
      Text('${filtered.length} de ${plural(all.length, 'rótulo')}',
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      search('Buscar destinatario, ciudad o código'),
      if (filtered.isEmpty) empty,
      // Una columna en celular y dos en tablet, web o escritorio.
      tiles([
        for (final r in filtered.take(productLimit)) panel([
          Row(children: [
            const ToneIcon(Icons.inventory_2_outlined, tone: IconTone.violet),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['recipient'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('${r['city'] ?? ''} · ${r['delivery'] ?? ''}', style: theme.textTheme.bodySmall),
                Text('${shippingLabelCode(r)} · ${displayStamp(r['at'])}',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            )),
          ]),
          ButtonGrid(children: [
            for (final (icon, label, run) in _labelActions(r))
              StackedButton(icon: icon, label: label, onPressed: run),
          ]),
        ]),
      ], max: 2, min: 340),
      showMore(filtered.length, productLimit, () { productLimit += 24; refresh(); }),
      ],
    ]);
  }
}

String _labelSummary(Data p) => switch (p['format']) {
  'A4' => 'Hoja A4 · ${p['perPage']} por hoja · ancho ${p['labelWidth']}%',
  'A5' => 'A5 · ancho ${p['labelWidth']}%',
  _ => '${p['format']}',
};

/// Formato del rótulo. Se usa para los próximos y para uno ya guardado.
class _LabelSettings extends StatefulWidget {
  final Data initial;
  final String action;
  const _LabelSettings({required this.initial, required this.action});
  @override
  State<_LabelSettings> createState() => _LabelSettingsState();
}

class _LabelSettingsState extends State<_LabelSettings> {
  late final Data d = shippingLabelPreferences({'shippingLabelSettings': widget.initial});
  static const _sizes = [
    ('A4', 'Hoja A4', 'Impresora común. Entran varios por hoja.'),
    ('A5', 'A5, media hoja', 'Un rótulo grande de 14.8 × 21 cm.'),
    ('A6', 'A6, 10.5 × 14.8 cm', 'Papel o etiqueta adhesiva individual.'),
    ('100 × 150 mm', 'Etiqueta 100 × 150 mm', 'Impresoras de etiquetas de envío.'),
    ('Ticket 80 mm', 'Ticket 80 mm', 'Impresora térmica de comprobantes.'),
  ];

  double get width => double.parse('${d['labelWidth']}');
  void change(String key, String value) => setState(() => d[key] = value);

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium));

  /// Opción con borde marcado, igual para tamaños y cantidad por hoja.
  Widget option({required bool selected, required VoidCallback onTap, required Widget child}) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(selected: selected, button: true, child: Material(
      color: selected ? cs.primary.withValues(alpha: .08) : cs.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1)),
      child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(12), child: child)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final adjustable = d['format'] == 'A4' || d['format'] == 'A5';
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 12, 8, 8), child: Row(children: [
        Expanded(child: Text('Formato del rótulo', style: theme.textTheme.titleLarge)),
        IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ])),
      const Divider(height: 1),
      Flexible(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          heading('Tamaño de papel'),
          for (final (value, title, detail) in _sizes) Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: option(selected: d['format'] == value, onTap: () => change('format', value),
              child: Row(children: [
                Icon(d['format'] == value ? Icons.check_circle : Icons.circle_outlined, size: 22,
                  color: d['format'] == value ? theme.colorScheme.primary : theme.colorScheme.outline),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  Text(detail, style: muted),
                ])),
              ]))),
          if (d['format'] == 'A4') ...[
            heading('Rótulos por hoja'),
            tiles([
              for (final n in ['1', '2', '3', '4'])
                option(selected: d['perPage'] == n, onTap: () => change('perPage', n),
                  child: Column(children: [
                    _SheetSketch(count: int.parse(n), width: width / 100, active: d['perPage'] == n),
                    const SizedBox(height: 8),
                    Text(n == '1' ? '1 rótulo' : '$n rótulos', textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall),
                  ])),
            ], max: 4, min: 104),
          ],
          if (adjustable) ...[
            heading('Ancho del rótulo'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (label, value) in const [('Rectangular', '100'), ('Intermedio', '85'), ('Cuadrado', '70')])
                ChoiceChip(label: Text(label), selected: d['labelWidth'] == value,
                  onSelected: (_) => change('labelWidth', value)),
            ]),
            Row(children: [
              Expanded(child: Slider(value: width, min: 60, max: 100, divisions: 8,
                label: '${width.round()}%',
                onChanged: (v) => change('labelWidth', '${v.round()}'))),
              SizedBox(width: 52, child: Text('${width.round()}%', textAlign: TextAlign.end,
                style: theme.textTheme.titleSmall)),
            ]),
          ],
          heading('Datos visibles'),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mostrar teléfonos'),
            value: d['showContact'] == 'Sí', onChanged: (v) => change('showContact', v ? 'Sí' : 'No')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mostrar DNI'),
            value: d['showDni'] == 'Sí', onChanged: (v) => change('showDni', v ? 'Sí' : 'No')),
        ]),
      )),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.all(16), child: FilledButton.icon(
        onPressed: () => Navigator.pop(context, d),
        icon: const Icon(Icons.check_rounded), label: Text(widget.action))),
    ]);
  }
}

/// Miniatura de la hoja con sus rótulos.
class _SheetSketch extends StatelessWidget {
  final int count;
  final double width;
  final bool active;
  const _SheetSketch({required this.count, required this.width, required this.active});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = active ? cs.primary : colorSwatchOutline;
    return Container(
      width: 46, height: 64, padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: paper,
        border: Border.all(color: ink), borderRadius: BorderRadius.circular(4)),
      child: Column(children: [
        for (var i = 0; i < count; i++) Expanded(child: Center(child: FractionallySizedBox(
          widthFactor: width, heightFactor: .74,
          child: DecoratedBox(decoration: BoxDecoration(
            color: ink.withValues(alpha: .45), borderRadius: BorderRadius.circular(2)))))),
      ]),
    );
  }
}

/// Formulario especializado: conserva las claves del historial y del PDF.
class _ShippingForm extends StatefulWidget {
  const _ShippingForm({required this.initial, required this.onSave});
  final Future<Data?> Function(Data) onSave;
  final Data initial;
  @override
  State<_ShippingForm> createState() => _ShippingFormState();
}

class _ShippingFormState extends State<_ShippingForm> {
  final _form = GlobalKey<FormState>();
  late final Data d = {...widget.initial};
  bool preview = false;
  bool saving = false;
  String? saveError;

  Future<void> submit() async {
    if (saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() { saving = true; saveError = null; });
    try {
      final record = await widget.onSave(<String, dynamic>{...d});
      if (!mounted) return;
      if (record != null) {
        Navigator.pop(context, record);
      } else {
        setState(() => saveError = 'No se guardó el rótulo. Tus datos se conservan; vuelve a intentar.');
      }
    } catch (e) {
      if (mounted) setState(() => saveError = 'No se pudo guardar · ${errorText(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget field(String key, String label, IconData icon, {bool required = false,
    TextInputType? keyboard, int lines = 1, String? Function(String)? check}) {
    return AppInput(
      key: ValueKey(key), label: label, value: '${d[key] ?? ''}',
      keyboardType: keyboard, maxLines: lines,
      onChanged: (v) => setState(() => d[key] = v.trim()),
      validator: (v) {
        final value = (v ?? '').trim();
        if (required && value.isEmpty) return 'Completa este campo';
        return check?.call(value);
      },
    );
  }

  Widget pair(Widget a, Widget b) => FormGrid(children: [a, b]);

  Widget section(IconData icon, String title, String subtitle, List<Widget> children) {
    return FormCard(
      contained: true, title: title, icon: icon,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          children[i],
        ],
      ]),
    );
  }

  Widget choice(String key, List<String> values) => Wrap(spacing: 8, runSpacing: 8,
    children: [for (final value in values) ChoiceChip(label: Text(value), selected: d[key] == value,
      onSelected: (_) => setState(() => d[key] = value))]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final delivery = d['delivery'];
    return PopScope(canPop: !saving, child: Scaffold(
      appBar: AppBar(
        title: const Text('Nuevo rótulo'),
        leading: IconButton(tooltip: 'Volver', onPressed: saving ? null : () => Navigator.pop(context), icon: const Icon(Icons.arrow_back)),
      ),
      body: SafeArea(top: false, child: AbsorbPointer(absorbing: saving,
        child: Form(key: _form, child: SingleChildScrollView(
          padding: const EdgeInsets.all(16), child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          section(Icons.person_outline, 'Destinatario', 'Quién recibe el paquete', [
            field('recipient', 'Nombre completo', Icons.person_outline, required: true),
            pair(field('phone', 'Celular', Icons.phone_outlined, required: true, keyboard: TextInputType.phone),
              field('dni', 'DNI (opcional)', Icons.badge_outlined, keyboard: TextInputType.number,
                check: (v) => v.isNotEmpty && !RegExp(r'^\d{8}$').hasMatch(v) ? 'Ingresa 8 dígitos' : null))]),
          const SizedBox(height: 12),
          section(Icons.local_shipping_outlined, 'Entrega', 'Elige cómo llegará el pedido', [
            const FieldLabel('Modalidad de entrega'),
            choice('delivery', ['Agencia', 'Domicilio', 'Recojo']),
            field('city', 'Ciudad de destino', Icons.location_city_outlined, required: true),
            if (delivery == 'Agencia') field('agency', 'Agencia de transporte', Icons.local_shipping_outlined, required: true),
            field('address', delivery == 'Domicilio' ? 'Dirección de entrega' : 'Dirección o referencia (opcional)', Icons.location_on_outlined, required: delivery == 'Domicilio'),
            const FieldLabel('Pago del flete'), choice('freight', ['Por cobrar', 'Pagado'])]),
          const SizedBox(height: 12),
          section(Icons.inventory_2_outlined, 'Paquete', 'Contenido y cuidados del envío', [
            pair(field('packages', 'Bultos', Icons.inventory_2_outlined, required: true, keyboard: TextInputType.number,
              check: (v) => (int.tryParse(v) ?? 0) < 1 ? 'Cantidad entera mayor a cero' : null),
              field('weight', 'Peso (kg, opcional)', Icons.scale_outlined, keyboard: const TextInputType.numberWithOptions(decimal: true),
                check: (v) => v.isNotEmpty && (!RegExp(r'^\d{1,8}([.,]\d{1,3})?$').hasMatch(v) || number(v) <= 0) ? 'Peso inválido' : null)),
            field('contents', 'Contenido (opcional)', Icons.description_outlined),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Contenido frágil'),
              secondary: const Icon(Icons.warning_amber_rounded), value: d['fragile'] == 'Sí',
              onChanged: (v) => setState(() => d['fragile'] = v ? 'Sí' : 'No')),
            field('note', 'Observaciones (opcional)', Icons.notes_outlined, lines: 2)]),
          const SizedBox(height: 12),
          section(Icons.storefront_outlined, 'Remitente', 'Datos de tu negocio', [
            field('sender', 'Nombre del negocio', Icons.store_outlined, required: true),
            field('senderPhone', 'Celular (opcional)', Icons.phone_outlined, keyboard: TextInputType.phone)]),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => setState(() => preview = !preview),
            icon: const Icon(Icons.visibility_outlined), label: Text(preview ? 'Ocultar resumen' : 'Ver resumen del rótulo')),
          if (preview) Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border.all(color: colors.outlineVariant), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RÓTULO DE ENVÍO', style: theme.textTheme.labelLarge), const Divider(),
              Text('De: ${d['sender'] ?? ''}'), Text('Para: ${d['recipient'] ?? ''}', style: theme.textTheme.titleLarge),
              Text('${d['phone'] ?? ''}'), const Divider(), Text('${d['city'] ?? ''} · $delivery'),
              Text('${d['packages']} bulto(s) · ${d['freight']}'), if (d['fragile'] == 'Sí') const Text('FRÁGIL'),
              Text('Resumen informativo. El PDF está disponible en el historial.', style: theme.textTheme.bodySmall)])),
        ])))))),
      ),
      bottomNavigationBar: SafeArea(top: false, child: Material(
        color: colors.surface, elevation: 2,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (saveError != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(saveError!, style: TextStyle(color: colors.error))),
            SizedBox(width: AppLayout.desk(context) ? 260 : double.infinity,
              child: FilledButton.icon(
                onPressed: saving ? null : submit,
                icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check_rounded),
                label: Text(saving ? 'Guardando…' : 'Guardar rótulo'),
              )),
          ]),
        ),
      )),
    ));
  }
}
