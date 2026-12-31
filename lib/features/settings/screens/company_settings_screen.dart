import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

/// Pantalla independiente para editar los datos esenciales de la empresa
/// que se muestran en el ticket: logo, nombre, RUC, dirección y pie.
class CompanySettingsScreen extends StatefulWidget {
  /// Datos actuales de la empresa.
  final Map<String, dynamic> company;

  /// Callback opcional para integrar selector nativo/web de imagen.
  final Future<String?> Function()? onPickLogo;
  final Future<bool> Function(Map<String, dynamic>)? onSave;
  final bool embedded;

  const CompanySettingsScreen({
    super.key,
    required this.company,
    this.onPickLogo,
    this.onSave,
    this.embedded = false,
  });

  @override
  State<CompanySettingsScreen> createState() => _CompanySettingsScreenState();
}

class _CompanySettingsScreenState extends State<CompanySettingsScreen> {
  final _formKey = GlobalKey<FormState>();

  // ── Campos del ticket ──
  late String _image; // logo (URL o dataUrl)
  late String _name; // nombre del negocio / empresa
  late String _ruc;
  late String _phone;
  late String _address; // dirección
  late String _ticketFooter; // pie de página del ticket

  bool _pickingLogo = false;
  bool _dirty = false;
  bool _saving = false;

  // Snapshot inicial para detectar cambios.
  late final Map<String, String> _initial;

  @override
  void initState() {
    super.initState();

    _image = _value('image');
    _name = _value('name');
    _ruc = _value('ruc');
    _phone = _value('phone');
    _address = _value('address');
    _ticketFooter = widget.company.containsKey('ticketFooter')
        ? _value('ticketFooter')
        : _value('footer');

    _initial = {
      'image': _image,
      'name': _name,
      'ruc': _ruc,
      'phone': _phone,
      'address': _address,
      'ticketFooter': _ticketFooter,
    };
  }

  String _value(String key) => widget.company[key]?.toString() ?? '';

  void _markDirty() {
    final changed =
        _image != _initial['image'] ||
        _name != _initial['name'] ||
        _ruc != _initial['ruc'] ||
        _phone != _initial['phone'] ||
        _address != _initial['address'] ||
        _ticketFooter != _initial['ticketFooter'];
    if (changed != _dirty) setState(() => _dirty = changed);
  }

  Future<void> _handlePickLogo() async {
    if (_pickingLogo) return;
    setState(() => _pickingLogo = true);
    try {
      String? picked;
      if (widget.onPickLogo != null) {
        picked = await widget.onPickLogo!.call();
      } else {
        final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        ));
        if (file != null) {
          final bytes = await file.readAsBytes();
          if (bytes.length > 4000000)
            throw StateError('Imagen demasiado grande');
          picked = await launchPhoto({
            'source': base64Encode(bytes),
            'size': 800,
          }).result;
        }
      }

      if (picked != null && picked.trim().isNotEmpty && mounted) {
        final raw = picked.trim();
        final source = raw.startsWith('data:image') ? raw.split(',').last : raw;
        String logo = source;
        if (widget.onPickLogo == null) {
          final edited = await photoStudio(context, source);
          if (!mounted || edited?['preview'] is! String) return;
          logo = edited!['preview'] as String;
        }
        setState(
          () => _image = logo.startsWith('data:image')
              ? logo.split(',').last
              : logo,
        );
        _markDirty();
      }
    } catch (_) {
      if (mounted)
        showNotice(context, 'No se pudo cargar el logo.');
    } finally {
      if (mounted) setState(() => _pickingLogo = false);
    }
  }

  Future<void> _editLogo() async {
    if (_image.isEmpty || _pickingLogo) return;
    setState(() => _pickingLogo = true);
    try {
      final raw = _image.startsWith('data:image') ? _image.split(',').last : _image;
      final result = await photoStudio(context, raw);
      if (mounted && result?['preview'] is String) {
        setState(() => _image = result!['preview'] as String);
        _markDirty();
      }
    } catch (_) {
      if (mounted) showNotice(context, 'No se pudo editar el logo.');
    } finally {
      if (mounted) setState(() => _pickingLogo = false);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    final footer = _ticketFooter.trim();
    final company = <String, dynamic>{
      ...widget.company,
      'image': _image.trim(),
      'name': _name.trim(),
      'ruc': _ruc.trim(),
      'phone': _phone.trim(),
      'address': _address.trim(),
      'ticketFooter': footer,
      'footer': footer, // compatibilidad
    };

    if (widget.onSave == null) {
      Navigator.pop(context, company);
      return;
    }
    setState(() => _saving = true);
    try {
      if (await widget.onSave!(company) && mounted) {
        _initial.addAll({
          'image': _image,
          'name': _name,
          'ruc': _ruc,
          'phone': _phone,
          'address': _address,
          'ticketFooter': _ticketFooter,
        });
        _markDirty();
        if (!widget.embedded) Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio';
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────
  // LOGO
  // ─────────────────────────────────────────────────────────────

  Widget _buildLogoImage(String raw) => StoredImage(raw,
    fallback: _logoPlaceholder(Theme.of(context).colorScheme));

  Widget _logoBox(ColorScheme cs) {
    final raw = _image.trim();
    final hasLogo = raw.isNotEmpty;
    final Widget? img = hasLogo ? _buildLogoImage(raw) : null;

    return Semantics(
      button: true,
      label: hasLogo ? 'Cambiar logo del ticket' : 'Subir logo del ticket',
      child: SizedBox(
        width: 72,
        height: 72,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Material(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.md),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _pickingLogo ? null : _handlePickLogo,
                child: AnimatedSwitcher(
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [...previous, if (current != null) current],
                  ),
                  duration: const Duration(milliseconds: 240),
                  child: img != null
                      ? Padding(
                          key: const ValueKey('logo-img'),
                          padding: const EdgeInsets.all(10),
                          child: img,
                        )
                      : _logoPlaceholder(cs),
                ),
              ),
            ),

            // Badge de estado
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: hasLogo ? cs.primary : cs.outline,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surface, width: 2),
                ),
                child: Icon(
                  hasLogo ? Icons.check_rounded : Icons.add_rounded,
                  size: 12,
                  color: hasLogo ? cs.onPrimary : cs.surface,
                ),
              ),
            ),

            // Quitar logo
            if (hasLogo)
              Positioned(
                bottom: -4,
                right: -4,
                child: Material(
                  color: cs.errorContainer,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      setState(() => _image = '');
                      _markDirty();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _logoPlaceholder(ColorScheme cs) {
    return Column(
      key: const ValueKey('logo-placeholder'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.add_photo_alternate_outlined,
          size: 26,
          color: cs.onSurfaceVariant,
        ),
        const SizedBox(height: 4),
        Text(
          'Logo',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: widget.embedded ? null : AppBar(
        title: const Text('Mi empresa'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(widget.embedded ? 24 : 16, 8, 16, 24),
          child: Align(
            alignment: widget.embedded ? Alignment.topLeft : Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.embedded ? 1200 : 720),
              child: AbsorbPointer(
                absorbing: _saving,
                child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Personaliza los datos de tu negocio que aparecerán '
                        'en los tickets y comprobantes de venta.',
                        textAlign: TextAlign.justify,
                        style: tt.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // ── Encabezado del ticket: logo + nombre ──
                    _TicketHeaderCard(
                      logo: _logoBox(cs),
                      name: _name,
                      onPickLogo: _pickingLogo ? null : _handlePickLogo,
                      picking: _pickingLogo,
                      hasLogo: _image.trim().isNotEmpty,
                    ),
                    if (_image.trim().isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _pickingLogo ? null : _editLogo,
                          icon: const Icon(Icons.crop_rotate),
                          label: const Text('Recortar o girar logo'),
                        ),
                      ),

                    const SizedBox(height: 16),

                    // ── Datos principales del ticket ──
                    FormCard(
                      contained: widget.embedded,
                      title: 'Datos del ticket',
                      icon: Icons.receipt_long_outlined,
                      child: FormGrid(
                        children: [
                          AppInput(
                            label: 'Nombre del negocio',
                            value: _name,
                            onChanged: (v) {
                              setState(() => _name = v);
                              _markDirty();
                            },
                            validator: _required,
                          ),
                          AppInput(
                            label: 'RUC (opcional)',
                            hint: '11 dígitos',
                            value: _ruc,
                            onChanged: (v) {
                              setState(() => _ruc = v);
                              _markDirty();
                            },
                            keyboardType: TextInputType.number,
                            validator: (value) {
                              final v = value?.trim() ?? '';
                              if (v.isNotEmpty &&
                                  !RegExp(r'^\d{11}$').hasMatch(v)) {
                                return 'Ingrese 11 dígitos';
                              }
                              return null;
                            },
                          ),
                          AppInput(
                            label: 'Teléfono (opcional)',
                            hint: 'Ej. 987654321',
                            value: _phone,
                            keyboardType: TextInputType.phone,
                            onChanged: (v) {
                              setState(() => _phone = v);
                              _markDirty();
                            },
                            validator: (value) {
                              final v = (value ?? '').replaceAll(
                                RegExp(r'[ ()-]'),
                                '',
                              );
                              return v.isEmpty ||
                                      RegExp(r'^\+?\d{7,15}$').hasMatch(v)
                                  ? null
                                  : 'Ingrese un teléfono válido';
                            },
                          ),
                          AppInput(
                            label: 'Dirección (opcional)',
                            value: _address,
                            onChanged: (v) {
                              setState(() => _address = v);
                              _markDirty();
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Pie de página separado ──
                    FormCard(
                      contained: widget.embedded,
                      title: 'Pie del ticket',
                      icon: Icons.notes_outlined,
                      child: AppInput(
                        label: 'Mensaje personalizado (opcional)',
                        maxLines: 4,
                        hint: '¡Gracias por tu compra!',
                        value: _ticketFooter,
                        onChanged: (v) {
                          setState(() => _ticketFooter = v);
                          _markDirty();
                        },
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
      ),

      // ── Botón fijo inferior ──
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(
            top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.embedded ? 1200 : 720),
                child: SizedBox(
                  width: widget.embedded ? 260 : double.infinity,
                  child: FilledButton.icon(
                    onPressed: _dirty && !_pickingLogo && !_saving ? _submit : null,
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(
                      _saving ? 'Guardando…' : 'Guardar cambios',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// HEADER CARD (logo + nombre + botón subir)
// ─────────────────────────────────────────────────────────────────

class _TicketHeaderCard extends StatelessWidget {
  final Widget logo;
  final String name;
  final VoidCallback? onPickLogo;
  final bool picking;
  final bool hasLogo;

  const _TicketHeaderCard({
    required this.logo,
    required this.name,
    required this.onPickLogo,
    required this.picking,
    required this.hasLogo,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final title = name.trim().isEmpty ? 'Tu negocio' : name.trim();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(14) > 19;
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Logo del negocio',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            );
            final action = OutlinedButton.icon(
              onPressed: onPickLogo,
              icon: picking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_rounded, size: 18),
              label: Text(hasLogo ? 'Cambiar' : 'Subir logo'),
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      logo,
                      const SizedBox(width: 16),
                      Expanded(child: details),
                    ],
                  ),
                  const SizedBox(height: 12),
                  action,
                ],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                logo,
                const SizedBox(width: 16),
                Expanded(child: details),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
      ),
    );
  }
}
