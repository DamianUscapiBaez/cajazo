import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/settings/widgets/payment_notices_card.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

class PaymentMethodsScreen extends StatefulWidget {
  final Shop shop;
  final Future<bool> Function(void Function()) onSave;
  final bool embedded;
  const PaymentMethodsScreen({super.key, required this.shop, required this.onSave, this.embedded = false});

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  bool _busy = false;
  List<Data> get _rows => widget.shop.rows('payments');
  bool _active(Data p) => p['status'] != 'Inactivo';
  String _provider(Data p) => (p['qrProvider'] ?? p['name'] ?? '').toString().trim().toLowerCase();
  Data? _qr(String provider) => _rows.where((p) => _provider(p) == provider).firstOrNull;

  IconData _paymentIcon(Data row) {
    if (row['kind'] == 'Efectivo') return Icons.payments_outlined;
    final name = _provider(row);
    if (name == 'yape' || name == 'plin') return Icons.smartphone_outlined;
    if (name.contains('tarjeta')) return Icons.credit_card_outlined;
    if (name.contains('transferencia')) return Icons.account_balance_outlined;
    if (name.contains('crédito') || name.contains('credito')) {
      return Icons.receipt_long_outlined;
    }
    return Icons.account_balance_wallet_outlined;
  }

  void _message(String message) {
    if (mounted) showNotice(context, message);
  }

  Future<void> _save(void Function() change, {String? done}) async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      if (!await widget.onSave(change)) {
        _message('No se pudieron guardar los cambios.');
      } else if (done != null) {
        _message(done);
      }
    } catch (_) {
      _message('No se pudieron guardar los cambios.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(Data row, bool enabled) async {
    if (!enabled && _rows.where(_active).length <= 1) {
      _message('Conserva al menos un método de pago activo.');
      return;
    }
    await _save(() => row['status'] = enabled ? 'Activo' : 'Inactivo');
  }

  Future<void> _pickQr(String provider) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1000, maxHeight: 1000, imageQuality: 90));
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 4000000) throw const FormatException('Imagen demasiado grande');
      final encoded = base64Encode(bytes);
      if (!mounted) return;
      final saved = await widget.onSave(() {
        final row = _qr(provider);
        if (row != null) {
          row['qrProvider'] = provider;
          row['image'] = encoded;
        } else {
          _rows.add({'name': provider == 'yape' ? 'Yape' : 'Plin', 'kind': 'Digital', 'status': 'Inactivo', 'qrProvider': provider, 'image': encoded});
        }
      });
      _message(saved ? 'Se guardó el QR de ${provider == 'yape' ? 'Yape' : 'Plin'}' : 'No se pudo guardar el QR.');
    } catch (_) {
      _message('No se pudo cargar el QR.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeQr(String provider) async {
    final confirmed = await confirmDialog(
      context,
      title: '¿Quitar código QR?',
      message: 'Los clientes ya no lo verán al pagar.',
      action: 'Quitar',
      danger: true,
    );
    if (!mounted || confirmed != true) return;
    await _save(() => _qr(provider)?.remove('image'), done: 'Se quitó el QR');
  }

  Widget _qrTile(String provider) {
    final row = _qr(provider);
    final raw = '${row?['image'] ?? ''}';
    final Widget preview = raw.isEmpty
        ? const Icon(Icons.qr_code_2, size: 36)
        : StoredImage(raw, cacheWidth: 640);
    return ListTile(
      leading: SizedBox(width: 48, height: 48, child: preview),
      title: Text(provider == 'yape' ? 'Yape' : 'Plin'),
      subtitle: Text(raw.isEmpty ? 'Sin QR registrado' : 'QR registrado'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (raw.isNotEmpty)
            IconButton(
              tooltip: 'Quitar QR',
              onPressed: _busy ? null : () => _removeQr(provider),
              icon: const Icon(Icons.delete_outline),
            ),
          IconButton(
            tooltip: raw.isEmpty ? 'Subir QR' : 'Cambiar QR',
            onPressed: _busy ? null : () => _pickQr(provider),
            icon: const Icon(Icons.upload_rounded),
          ),
        ],
      ),
      onTap: raw.isEmpty || _busy ? null : () => showDialog<void>(
        context: context,
        builder: (ctx) => AppDialog(
          title: provider == 'yape' ? 'QR de Yape' : 'QR de Plin',
          icon: Icons.qr_code_2,
          primary: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
          child: AspectRatio(aspectRatio: 1, child: preview),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: const Text('Métodos de pago')),
      body: SafeArea(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(
        padding: widget.embedded ? AppSpace.margins(box.maxWidth)
            : const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_busy) const LinearProgressIndicator(),
          BlockColumns(max: 2, spacing: 24, blocks: [
          (1, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.embedded) ...[
            Text('Métodos que aceptas', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
          ],
          Text('Activa los métodos de pago que acepta tu negocio.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Card(margin: EdgeInsets.zero, child: Column(children: [
            for (final (index, row) in _rows.indexed) ...[
              if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                title: Text('${row['name']}'),
                leading: ToneIcon(_paymentIcon(row)),
                trailing: Switch(
                  value: _active(row),
                  onChanged: _busy ? null : (value) => _toggle(row, value),
                ),
              ),
            ],
          ])),
          ])),
          (1, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Códigos QR', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Sube tus propios QR de Yape y Plin. Los clientes los escanean al pagar.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Card(margin: EdgeInsets.zero, child: Column(children: [_qrTile('yape'), const Divider(height: 1), _qrTile('plin')])),
          const SizedBox(height: 24),
          const PaymentNoticesCard(),
          ])),
          ]),
        ]),
      ))),
    );
  }
}
