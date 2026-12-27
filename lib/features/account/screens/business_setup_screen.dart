// Cajazo | Datos del negocio al empezar. Solo el nombre es obligatorio.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/icon_field.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

/// Falta registrar el negocio: la base es nueva o conserva el nombre de fábrica.
bool needsBusinessSetup(Shop shop) {
  if (shop.data['businessReady'] == true) return false;
  final company = shop.data['company'];
  final name = company is Map ? '${company['name'] ?? ''}'.trim() : '';
  return name.isEmpty || name == 'Mi negocio';
}

/// Pide los datos que salen en la app y en los tickets, o recupera una copia.
/// Se editan después en Ajustes, Mi empresa.
class BusinessSetupScreen extends StatefulWidget {
  final Shop shop;
  final VoidCallback onDone;
  const BusinessSetupScreen({super.key, required this.shop, required this.onDone});
  @override
  State<BusinessSetupScreen> createState() => _BusinessSetupState();
}

class _BusinessSetupState extends State<BusinessSetupScreen> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController(), phone = TextEditingController(),
      ruc = TextEditingController(), address = TextEditingController();
  String logo = '';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final c in [name, phone, ruc, address]) { c.dispose(); }
    super.dispose();
  }

  Future<void> execute(Future<bool> Function() action) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    var done = false;
    try {
      done = await action();
    } catch (e) {
      error = errorText(e);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (done) widget.onDone();
  }

  Future<bool> store() async {
    if (!formKey.currentState!.validate()) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    final shop = widget.shop;
    final current = shop.data['company'];
    await shop.commit(() {
      shop.data['company'] = <String, dynamic>{
        if (current is Map) ...current.cast<String, dynamic>(),
        if (logo.isNotEmpty) 'image': logo,
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'ruc': ruc.text.trim(),
        'address': address.text.trim(),
      };
      shop.data['businessReady'] = true;
    });
    return true;
  }

  /// Solo aparece con la base vacía, así que no reemplaza ventas ni productos.
  Future<bool> restore() async {
    final copy = await readBackup();
    if (copy == null) return false;
    final shop = widget.shop;
    await shop.commit(() {
      copy['revision'] = shop.data['revision'];
      copy['realtimeEnabled'] = false;
      copy['guestAccepted'] = true;
      copy['businessReady'] = true;
      shop.data = copy;
    });
    return true;
  }

  /// Elige la imagen y la recorta, igual que en Ajustes, Mi empresa.
  Future<bool> pickLogo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery,
      maxWidth: 800, maxHeight: 800, imageQuality: 85);
    if (file == null) return false;
    final bytes = await file.readAsBytes();
    if (bytes.length > 4000000) throw StateError('La imagen es demasiado grande.');
    final source = await launchPhoto({'source': base64Encode(bytes), 'size': 800}).result;
    if (!mounted) return false;
    final edited = await photoStudio(context, source.split(',').last);
    final preview = edited?['preview'];
    if (mounted && preview is String) setState(() => logo = preview.split(',').last);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // En tablet y web se mantiene una columna centrada, con todo más grande.
    final large = MediaQuery.sizeOf(context).width >= 600;
    final side = large ? 32.0 : 28.0;
    final empty = widget.shop.rows('products').isEmpty && widget.shop.rows('sales').isEmpty;
    final start = ChargeButton(label: 'Empezar a vender',
      onPressed: busy ? null : () => execute(store));
    Widget column(Widget child, EdgeInsets padding) => Center(heightFactor: 1,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 560 + side * 2),
        child: Padding(padding: padding, child: child)));
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, centerTitle: false, titleSpacing: 0,
        toolbarHeight: large ? 88 : 72,
        backgroundColor: cs.primaryFixed, foregroundColor: Colors.white,
        shape: AwningShape.of(context),
        title: SizedBox(width: double.infinity, child: column(
          Align(alignment: Alignment.centerLeft, child: Text('Datos de tu negocio',
            style: displayType(large ? 32 : 24, color: Colors.white, height: 1.2))),
          EdgeInsets.symmetric(horizontal: side)))),
      body: SafeArea(child: Column(children: [
        Expanded(child: SingleChildScrollView(
          child: column(AbsorbPointer(absorbing: busy, child: Form(key: formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Aparecen en tus tickets.', style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: large ? 18 : 15.5, color: cs.onSurfaceVariant)),
              SizedBox(height: large ? 24 : 16),
              logoRow(large),
              ...fields(large),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 16),
                child: Text(error!, style: TextStyle(color: cs.error))),
              if (large) ...[const SizedBox(height: 36), start],
              if (empty) Padding(padding: const EdgeInsets.only(top: 12),
                child: TextButton(onPressed: busy ? null : () => execute(restore),
                  child: const Text('Ya tengo una copia de seguridad'))),
            ]))), EdgeInsets.fromLTRB(side, large ? 44 : 30, side, 20)))),
        // En celular el botón queda fijo, al alcance del pulgar.
        if (!large) Padding(padding: EdgeInsets.fromLTRB(side, 8, side, 16), child: start),
      ])),
    );
  }

  Widget logoRow(bool large) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = large ? 96.0 : 76.0;
    final icon = Icon(Icons.photo_camera_outlined, size: 32, color: cs.primary);
    return Semantics(button: true, child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: busy ? null : () => execute(pickLogo),
      child: Row(children: [
        Container(width: size, height: size, clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22),
            color: cs.primaryFixed.withValues(alpha: .18)),
          child: logo.isEmpty ? icon : StoredImage(logo, fallback: icon)),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(logo.isEmpty ? 'Subir logo' : 'Cambiar logo', style: TextStyle(
            fontSize: large ? 19 : 16, fontWeight: FontWeight.w700, color: cs.primary)),
          const SizedBox(height: 4),
          Text('Puedes hacerlo después', style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: large ? 16 : 14, color: cs.onSurfaceVariant)),
        ])),
      ])));
  }

  List<Widget> fields(bool large) {
    final gap = SizedBox(height: large ? 24 : 16);
    final phoneField = IconField(label: 'Teléfono', hint: '987 654 321', optional: true,
      icon: Icons.phone_outlined, controller: phone, large: large,
      keyboardType: TextInputType.phone, validator: (v) {
        final clean = (v ?? '').replaceAll(RegExp(r'[ ()-]'), '');
        return clean.isEmpty || RegExp(r'^\+?\d{7,15}$').hasMatch(clean)
            ? null : 'Escribe un teléfono válido';
      });
    final rucField = IconField(label: 'RUC', hint: '11 dígitos', optional: true,
      icon: Icons.badge_outlined, controller: ruc, large: large,
      keyboardType: TextInputType.number, validator: (v) {
        final clean = (v ?? '').trim();
        return clean.isEmpty || RegExp(r'^\d{11}$').hasMatch(clean)
            ? null : 'El RUC tiene 11 dígitos';
      });
    return [
      SizedBox(height: large ? 32 : 20),
      IconField(label: 'Nombre del negocio', hint: 'Bodega La Esquina',
        icon: Icons.storefront_outlined, controller: name, large: large,
        capitalization: TextCapitalization.words,
        validator: (v) => (v ?? '').trim().isEmpty
            ? 'Escribe el nombre de tu negocio' : null),
      gap,
      if (large) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: phoneField), const SizedBox(width: 16), Expanded(child: rucField),
      ]) else ...[phoneField, gap, rucField],
      gap,
      IconField(label: 'Dirección', hint: 'Calle y número', optional: true,
        icon: Icons.location_on_outlined, controller: address, large: large,
        capitalization: TextCapitalization.sentences,
        keyboardType: TextInputType.streetAddress),
    ];
  }
}
