// Modal de operaciones de dinero. El retiro solo afecta al efectivo físico.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';

import '../repositories/cash_repository.dart';
import 'cash_widgets.dart';

Future<Data?> cashMovementModal(BuildContext context, CashRepository repo,
    Data session, String type) => adaptiveModal<Data>(
      context, _CashMovementForm(repo: repo, session: session, type: type));

class _CashMovementForm extends StatefulWidget {
  final CashRepository repo;
  final Data session;
  final String type;
  const _CashMovementForm({required this.repo, required this.session, required this.type});
  @override
  State<_CashMovementForm> createState() => _CashMovementFormState();
}

class _CashMovementFormState extends State<_CashMovementForm> {
  String method = 'Efectivo';
  List<String> get concepts => switch (widget.type) {
    'Egreso' => ['Compra de insumos', 'Transporte', 'Servicios', 'Pago a proveedor', 'Otro gasto'],
    'Retiro' => ['Depósito al banco', 'Retiro del propietario', 'Resguardo de efectivo', 'Otro retiro'],
    _ => ['Fondo adicional', 'Devolución de dinero', 'Otro ingreso'],
  };
  late String concept = concepts.first;
  final amount = TextEditingController();
  final note = TextEditingController();

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.repo.shop.expectedMethod(widget.session, method);
    final value = cashInput(amount.text);
    final valid = value != null && value > 0 &&
      (widget.type == 'Ingreso' ? value <= maxMoney : value <= available);
    final t = Theme.of(context);
    return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Registrar ${widget.type.toLowerCase()}', style: t.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(switch(widget.type) {
          'Egreso' => 'Pago de un gasto operativo del negocio.',
          'Retiro' => 'Retira efectivo sin registrarlo como gasto.',
          _ => 'Añade dinero que no corresponde a una venta.',
        }),
        const SizedBox(height: 18),
        DropdownButtonFormField<String>(
          initialValue: concept, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Concepto'),
          items: [for (final c in concepts) DropdownMenuItem(value: c, child: Text(c))],
          onChanged: (v) { if (v != null) setState(() => concept = v); }),
        if (widget.type != 'Retiro') ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: method, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Método'),
            items: [for(final m in widget.repo.movementMethods)
              DropdownMenuItem(value: m, child: Text(m))],
            onChanged: (v) { if(v != null) setState(() => method = v); }),
        ],
        const SizedBox(height: 14),
        CashMoneyField(controller: amount, label: 'Importe',
          max: widget.type == 'Ingreso' ? maxMoney : null, onChanged: () => setState(() {})),
        const SizedBox(height: 8),
        Text('Disponible: ${money(available)}'),
        if (widget.type != 'Ingreso' && value != null && value > available)
          Text('El importe excede el saldo.', style: TextStyle(color: t.colorScheme.error)),
        const SizedBox(height: 14),
        TextField(controller: note, maxLines: 2,
          decoration: const InputDecoration(labelText: 'Detalle (opcional)')),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: !valid ? null : () => Navigator.pop(context,
          <String,dynamic>{'method':method, 'amount':value,
            'note': [concept, if (note.text.trim().isNotEmpty) note.text.trim()].join(' · ')}),
          icon: const Icon(Icons.check), label: Text('Guardar ${widget.type.toLowerCase()}')),
      ]),
    );
  }
}
