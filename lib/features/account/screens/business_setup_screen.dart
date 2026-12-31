// Cajita | Datos del negocio al empezar. Solo el nombre es obligatorio.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/features/settings/widgets/backup_password.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';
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

  // Con cuenta, primero se busca si el negocio ya existe.
  bool checking = false, recovering = false, fresh = false, unreachable = false, keepCopy = true;
  CloudCopy? copy;
  Shop? guest;

  @override
  void initState() {
    super.initState();
    if (cloudUser != null) lookUp();
  }

  Future<void> lookUp() async {
    setState(() { checking = true; unreachable = false; error = null; });
    try {
      copy = await findCloudCopy().timeout(const Duration(seconds: 20));
    } catch (_) {
      unreachable = true;
    }
    try {
      final local = Shop();
      await local.load();
      if (local.rows('products').isNotEmpty || local.rows('sales').isNotEmpty) guest = local;
    } catch (_) { /* Sin datos anteriores en este equipo. */ }
    if (!mounted) return;
    // Con una copia y nada en este equipo no hay qué elegir: el negocio vuelve solo.
    if (copy != null && guest == null) {
      setState(() => recovering = true);
      try {
        await recover();
        if (mounted) widget.onDone();
        return;
      } catch (e) {
        error = errorText(e);
      }
      if (!mounted) return;
    }
    setState(() { checking = false; recovering = false; });
  }

  Future<bool> recover() async {
    final shop = widget.shop;
    final data = await readCloudCopy(shop.data['revision'] as int);
    await shop.commit(() => shop.data = data);
    return true;
  }

  /// Copia lo que ya había en este equipo; el original queda intacto.
  Future<bool> adopt() async {
    final shop = widget.shop;
    final data = decodeBackup(jsonEncode(guest!.data));
    await shop.commit(() {
      data['revision'] = shop.data['revision'];
      data['businessReady'] = true;
      data['cloudCopy'] = keepCopy;
      shop.data = data;
    });
    return true;
  }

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
      if (cloudUser != null) shop.data['cloudCopy'] = keepCopy;
    });
    return true;
  }

  /// Solo aparece con la base vacía, así que no reemplaza ventas ni productos.
  Future<bool> restore() async {
    final copy = await readBackup((wrong) async => mounted ? askBackupPassword(context, wrong: wrong) : null);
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
    final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(source: ImageSource.gallery,
      maxWidth: 800, maxHeight: 800, imageQuality: 85));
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
    final choosing = !fresh && (copy != null || guest != null || unreachable);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, centerTitle: false, titleSpacing: 0,
        toolbarHeight: large ? 88 : 72,
        backgroundColor: cs.primaryFixed, foregroundColor: Colors.white,
        shape: AwningShape.of(context),
        title: SizedBox(width: double.infinity, child: column(
          Align(alignment: Alignment.centerLeft, child: Text(checking || choosing ? 'Tu negocio' : 'Datos de tu negocio',
            style: displayType(large ? 32 : 24, color: Colors.white, height: 1.2))),
          EdgeInsets.symmetric(horizontal: side)))),
      body: SafeArea(child: checking
        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(), const SizedBox(height: 16),
            Text(recovering ? 'Recuperando ${copy!.business}…' : 'Buscando tu negocio…')]))
        : choosing ? SingleChildScrollView(child: column(options(large),
            EdgeInsets.fromLTRB(side, large ? 48 : 36, side, 24)))
        : Column(children: [
        Expanded(child: SingleChildScrollView(
          child: column(AbsorbPointer(absorbing: busy, child: Form(key: formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (cloudUser != null) accountRow(),
              Text('Aparecen en tus tickets.', style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: large ? 18 : 15.5, color: cs.onSurfaceVariant)),
              SizedBox(height: large ? 24 : 16),
              logoRow(large),
              ...fields(large),
              if (cloudUser != null) copySwitch(),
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

  /// Cuenta con la que se entró, para corregirla antes de seguir.
  Widget accountRow() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(color: cs.primaryFixed.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.account_circle, size: 30, color: cs.primary),
        const SizedBox(width: 12),
        Expanded(child: Text(cloudUser?.email ?? 'Tu cuenta', overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface))),
        TextButton(onPressed: busy ? null : () => execute(() async {
            await cloudSignOut();
            return false;
          }), child: const Text('Cambiar')),
      ]));
  }

  Widget copySwitch() => Padding(padding: const EdgeInsets.only(top: 12),
    child: SwitchListTile(contentPadding: EdgeInsets.zero, value: keepCopy,
      onChanged: (on) => setState(() => keepCopy = on),
      title: const Text('Guardar una copia en mi cuenta'),
      subtitle: const Text('Para recuperar ventas, clientes y productos si cambias de celular.')));

  /// El negocio ya existe en la cuenta o en este equipo.
  Widget options(bool large) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final found = copy, local = guest;
    final localName = local == null ? '' : '${(local.data['company'] as Map)['name'] ?? ''}';
    final body = theme.textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant);
    final tall = FilledButton.styleFrom(minimumSize: const Size.fromHeight(56),
      textStyle: displayType(18, height: 1.2));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      accountRow(),
      Align(alignment: Alignment.centerLeft, child: Container(width: 76, height: 76,
        decoration: BoxDecoration(color: cs.primaryFixed, borderRadius: BorderRadius.circular(22)),
        child: Icon(found == null && local == null
            ? Icons.cloud_off_outlined : Icons.storefront_outlined,
          size: 36, color: cs.onPrimaryFixed))),
      const SizedBox(height: 20),
      if (found != null) ...[
        Text(found.business.isEmpty ? 'Encontramos tu negocio' : found.business,
          style: displayType(large ? 36 : 30, color: cs.onSurface, height: 1.1)),
        const SizedBox(height: 8),
        Text('Copia del ${cloudCopyDate(found.updatedAt)}', style: body),
        const SizedBox(height: 28),
        FilledButton(style: tall, onPressed: busy ? null : () => execute(recover),
          child: Text(busy ? 'Un momento…' : 'Recuperar mi negocio')),
      ] else if (unreachable) ...[
        Text('No pudimos buscar tu copia',
          style: displayType(large ? 36 : 30, color: cs.onSurface, height: 1.1)),
        const SizedBox(height: 8),
        Text('Revisa tu Internet antes de empezar un negocio nuevo.', style: body),
        const SizedBox(height: 28),
        FilledButton(style: tall, onPressed: busy ? null : lookUp,
          child: const Text('Buscar otra vez')),
      ] else ...[
        Text(localName.isEmpty ? 'Tu negocio' : localName,
          style: displayType(large ? 36 : 30, color: cs.onSurface, height: 1.1)),
        const SizedBox(height: 8),
        Text('Está guardado en este equipo. Puedes pasarlo a tu cuenta.', style: body),
        const SizedBox(height: 20),
      ],
      if (local != null) ...[
        if (found != null || unreachable) const SizedBox(height: 24),
        copySwitch(),
        const SizedBox(height: 12),
        if (found == null && !unreachable)
          FilledButton(style: tall, onPressed: busy ? null : () => execute(adopt),
            child: const Text('Usar estos datos'))
        else
          OutlinedButton(onPressed: busy ? null : () => execute(adopt),
            child: const Text('Usar los datos de este equipo')),
      ],
      const SizedBox(height: 12),
      TextButton(onPressed: busy ? null : () => setState(() => fresh = true),
        child: const Text('Empezar un negocio nuevo')),
      if (error != null) Text(error!, style: TextStyle(color: cs.error)),
    ]);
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
