import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/compact_dropdown.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';

import '../repositories/contact_repository.dart';

/// Devuelve el nombre solo después de guardar; no descarta la edición si falla.
Future<String?> showQuickClientSheet(BuildContext context, ContactRepository repository,
    {String collection = 'customers', Data? old, bool quick = true}) =>
  adaptiveModal<String>(context, QuickClientSheet(repository: repository,
    collection: collection, old: old, quick: quick), maxWidth: quick ? 480 : 720,
    dismissible: false);

class QuickClientSheet extends StatefulWidget {
  final ContactRepository repository;
  final String collection;
  final Data? old;
  final bool quick;
  const QuickClientSheet({super.key, required this.repository,
    this.collection = 'customers', this.old, this.quick = true});
  @override
  State<QuickClientSheet> createState() => _QuickClientSheetState();
}

class _QuickClientSheetState extends State<QuickClientSheet> {
  final key = GlobalKey<FormState>();
  late final draft = <String, dynamic>{...?widget.old};
  late bool expanded = !widget.quick || widget.old != null;
  bool busy = false;
  String? error;

  Future<void> save() async {
    if (busy || !key.currentState!.validate()) return;
    final issue = widget.repository.validate(widget.collection, draft, old: widget.old);
    if (issue != null) { setState(() => error = issue); return; }
    setState(() { busy = true; error = null; });
    try {
      final ok = await widget.repository.upsert(widget.collection, draft, old: widget.old);
      if (!mounted) return;
      if (ok) {
        final name = '${draft['name']}'.trim();
        showNotice(context, '${widget.old == null ? 'Se creó' : 'Se actualizó'} $name');
        Navigator.pop(context, name);
      } else setState(() => error = 'No se guardó el contacto. Intenta nuevamente.');
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar. Revisa la conexión con los datos.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(String field, String label, {TextInputType? keyboard, int lines = 1}) =>
    TextFormField(initialValue: '${draft[field] ?? ''}', enabled: !busy,
      decoration: InputDecoration(labelText: label), keyboardType: keyboard,
      maxLines: lines,
      onChanged: (value) => draft[field] = value,
      validator: field == 'name' ? (value) => (value ?? '').trim().isEmpty ? 'Escribe el nombre' : null : null);

  @override
  Widget build(BuildContext context) {
    final customer = widget.collection == 'customers';
    final noun = customer ? 'cliente' : 'proveedor';
    return PopScope(canPop: !busy, child: Form(key: key, child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Row(children: [
            ToneIcon(customer ? Icons.person_add_alt_1_outlined : Icons.local_shipping_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text('${widget.old == null ? 'Nuevo' : 'Editar'} $noun',
              style: Theme.of(context).textTheme.titleLarge)),
            IconButton(tooltip: 'Cerrar', onPressed: busy ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close)),
          ])),
        const Divider(height: 1),
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormGrid(children: [field('name', 'Nombre completo'),
              field('phone', 'Celular (opcional)', keyboard: TextInputType.phone)]),
            const SizedBox(height: 12),
            if (widget.quick) TextButton.icon(
              onPressed: busy ? null : () => setState(() => expanded = !expanded),
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(expanded ? 'Menos datos' : 'Más datos opcionales')),
            if (expanded) ...[
              const SizedBox(height: 8),
              FormGrid(children: [
                CompactDropdown(label: 'Tipo de documento', value: '${draft['docType'] ?? 'Sin documento'}',
                  options: const ['Sin documento', 'DNI', 'RUC', 'CE', 'Pasaporte'],
                  onChanged: busy ? null : (v) => setState(() => draft['docType'] = v)),
                field('document', 'Documento (opcional)'),
                field('email', 'Correo (opcional)', keyboard: TextInputType.emailAddress),
                field('address', 'Dirección (opcional)'),
              ]),
              const SizedBox(height: 12),
              field('note', 'Nota (opcional)', lines: 2),
            ],
            if (error != null) ...[const SizedBox(height: 12),
              Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
          ]))),
        if (busy) const LinearProgressIndicator(),
        const Divider(height: 1),
        Padding(padding: const EdgeInsets.all(16), child: ButtonPair(
          secondary: OutlinedButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
          primary: FilledButton(onPressed: busy ? null : save,
            child: Text(busy ? 'Guardando…' : 'Guardar $noun')))),
      ]),
    )));
  }
}
