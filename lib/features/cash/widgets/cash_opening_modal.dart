// Corrección y anulación se muestran como modal inferior en móvil y diálogo
// en escritorio. La validación definitiva vive en CashRepository.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';

import '../repositories/cash_repository.dart';
import 'cash_widgets.dart';

Future<Data?> cashOpeningModal(BuildContext context, CashRepository repo,
    Data session, {bool cancel = false}) =>
  adaptiveModal<Data>(context, _OpeningEditor(repo: repo, session: session, cancel: cancel));

class _OpeningEditor extends StatefulWidget {
  final CashRepository repo;
  final Data session;
  final bool cancel;
  const _OpeningEditor({required this.repo, required this.session, required this.cancel});
  @override
  State<_OpeningEditor> createState() => _OpeningEditorState();
}

class _OpeningEditorState extends State<_OpeningEditor> {
  String decimal(int value) => (value / 100).toStringAsFixed(2);
  late final cash = TextEditingController(text: decimal(number(widget.session['opening']).round()));
  late final methods = {
    for (final m in widget.repo.digitalMethods(widget.session))
      m: TextEditingController(text: (widget.session['openingMethods'] as Map?)?.containsKey(m) == true
          ? decimal(methodAmount(widget.session, 'openingMethods', m)) : ''),
  };
  final reason = TextEditingController();

  @override
  void dispose() {
    cash.dispose(); reason.dispose();
    for (final c in methods.values) { c.dispose(); }
    super.dispose();
  }

  late final limit = widget.repo.openingLimit('${widget.session['box']}');
  bool within(TextEditingController c, int max) {
    final value = cashInput(c.text);
    return value != null && value <= max;
  }

  void changed() => setState(() {});
  @override
  Widget build(BuildContext context) {
    final valid = reason.text.trim().isNotEmpty && (widget.cancel ||
      (within(cash, limit) && methods.values.every((c) =>
        c.text.trim().isEmpty || within(c, maxMoney))));
    return SingleChildScrollView(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.cancel ? 'Anular apertura' : 'Corregir apertura',
          style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(widget.cancel
          ? 'Se conservará un registro de la anulación. Solo es posible si no hubo operaciones.'
          : 'Ajusta los fondos iniciales. Los cobros y movimientos ya registrados no cambiarán.'),
        if (!widget.cancel) ...[
          const SizedBox(height: 20),
          CashMoneyField(controller: cash, label: 'Efectivo inicial', max: limit, onChanged: changed),
          for (final e in methods.entries) ...[
            const SizedBox(height: 12),
            CashMoneyField(controller: e.value, label: 'Saldo inicial de ${e.key} (opcional)', max: maxMoney, onChanged: changed),
          ],
        ],
        const SizedBox(height: 16),
        TextField(controller: reason, onChanged: (_) => changed(), maxLines: 2,
          decoration: const InputDecoration(labelText: 'Motivo')),
        const SizedBox(height: 20),
        FilledButton(onPressed: !valid ? null : () => Navigator.pop(context, <String, dynamic>{
          if (!widget.cancel) 'cash': cashInput(cash.text),
          if (!widget.cancel) 'digital': <String, int>{for (final e in methods.entries)
            if (cashInput(e.value.text) != null) e.key: cashInput(e.value.text)!},
          'reason': reason.text.trim(),
        }), child: Text(widget.cancel ? 'Confirmar anulación' : 'Guardar corrección')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      ]),
    );
  }
}
