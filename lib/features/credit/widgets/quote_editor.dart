import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/directories/repositories/contact_repository.dart';
import 'package:pos_pro/features/directories/widgets/quick_client_sheet.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/compact_dropdown.dart';

import 'quote_template_picker.dart';

Future<bool?> showQuoteEditor(BuildContext context, {required ContactRepository contacts,
  required String customer, required String note, required int total,
  required QuoteTemplate template, required int accent,
  required Future<bool> Function(Data) onSave}) =>
  adaptiveModal<bool>(context, _QuoteEditor(contacts: contacts, customer: customer,
    note: note, total: total, template: template, accent: accent, onSave: onSave),
    maxWidth: 860, dismissible: false);

class _QuoteEditor extends StatefulWidget {
  final ContactRepository contacts;
  final String customer, note;
  final int total, accent;
  final QuoteTemplate template;
  final Future<bool> Function(Data) onSave;
  const _QuoteEditor({required this.contacts, required this.customer,
    required this.note, required this.total, required this.template,
    required this.accent, required this.onSave});
  @override
  State<_QuoteEditor> createState() => _QuoteEditorState();
}

class _QuoteEditorState extends State<_QuoteEditor> {
  late String customer = widget.customer;
  late final note = TextEditingController(text: widget.note);
  late QuoteTemplate template = widget.template;
  String valid = '';
  String? error;
  bool busy = false;

  @override
  void dispose() { note.dispose(); super.dispose(); }

  Future<void> save() async {
    if (busy) return;
    if (customer != 'Público general' && !widget.contacts.customerNames().contains(customer)) {
      setState(() => error = 'Selecciona un cliente válido.'); return;
    }
    setState(() { busy = true; error = null; });
    try {
      final ok = await widget.onSave({'customer': customer, 'valid': valid,
        'note': note.text.trim(), 'template': template.key, 'accent': widget.accent});
      if (!mounted) return;
      if (ok) Navigator.pop(context, true);
      else setState(() => error = 'No se pudo guardar. El pedido sigue intacto.');
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar. Intenta nuevamente.');
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> datePicker() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(context: context, initialDate: DateTime.tryParse(valid) ?? today,
      firstDate: today, lastDate: DateTime(today.year + 5, 12, 31));
    if (mounted && day != null) setState(() => valid = day.toIso8601String().substring(0, 10));
  }

  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy, child: ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .88),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 12, 12), child: Row(children: [
        const Icon(Icons.request_quote_outlined), const SizedBox(width: 10),
        Expanded(child: Text('Nueva cotización', style: Theme.of(context).textTheme.titleLarge)),
        IconButton(tooltip: 'Cerrar', onPressed: busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ])),
      const Divider(height: 1),
      Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(20), children: [
        CompactDropdown(label: 'Cliente', value: customer,
          options: ['Público general', ...widget.contacts.customerNames().where((n) => n != 'Público general')],
          onChanged: busy ? null : (v) => setState(() => customer = v),
          onAdd: busy ? null : () async {
            final result = await showQuickClientSheet(context, widget.contacts);
            if (mounted && result != null) setState(() => customer = result);
          }, addTooltip: 'Nuevo cliente'),
        const SizedBox(height: 14),
        OutlinedButton.icon(onPressed: busy ? null : datePicker, icon: const Icon(Icons.calendar_today_outlined),
          label: Text(valid.isEmpty ? 'Vigencia (opcional)' : 'Válida hasta $valid')),
        if (valid.isNotEmpty) TextButton(onPressed: busy ? null : () => setState(() => valid = ''), child: const Text('Quitar fecha')),
        const SizedBox(height: 14),
        TextField(controller: note, enabled: !busy, maxLines: 3, decoration: const InputDecoration(labelText: 'Nota (opcional)')),
        const SizedBox(height: 18),
        Text('Diseño del documento', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        QuoteTemplatePicker(selected: template, accent: Color(widget.accent),
          onChanged: busy ? null : (v) => setState(() => template = v)),
        if (error != null) ...[const SizedBox(height: 12),
          Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
      ])),
      if (busy) const LinearProgressIndicator(),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [const Expanded(child: Text('Total de la cotización')), Text(money(widget.total), style: Theme.of(context).textTheme.titleLarge)]),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: busy ? null : save, icon: const Icon(Icons.check), label: Text(busy ? 'Guardando…' : 'Crear cotización')),
      ])),
    ]),
  ));
}
