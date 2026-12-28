// Cajazo | Configuración del negocio y preferencias.
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:pos_pro/features/tutorial/screens/tutorial_screen.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/account/screens/welcome.dart';
import 'package:pos_pro/features/settings/screens/company_settings_screen.dart';
import 'package:pos_pro/features/settings/screens/privacy_screen.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart' show playRelease;
import 'package:pos_pro/features/settings/screens/payment_methods_screen.dart';
import 'package:pos_pro/features/settings/widgets/photo_settings_card.dart';
import 'package:pos_pro/features/subscriptions/repositories/plan_usage_repository.dart';
import 'package:pos_pro/features/subscriptions/screens/plans_screen.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/directory_labels.dart' show modes;
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/option_picker.dart';

import '../widgets/brand_color_picker.dart';
import 'printer_settings_screen.dart';

/// Configuración general de Cajazo.
mixin SettingsModule on WorkspaceState {
  // ─────────────────────────────────────────────
  // CONFIRMACIONES
  // ─────────────────────────────────────────────

  @override
  Future<bool> confirm(String msg, {String? detail, String action = 'Confirmar',
      String cancel = 'Cancelar', bool danger = false, IconData? icon}) {
    // «¿Pregunta? Explicación» se separa en título y texto.
    final cut = detail == null ? msg.indexOf('? ') : -1;
    return confirmDialog(context,
      title: cut < 0 ? msg : msg.substring(0, cut + 1),
      message: cut < 0 ? detail : msg.substring(cut + 2),
      action: action, cancel: cancel, danger: danger, icon: icon);
  }

  // ─────────────────────────────────────────────
  // APARIENCIA
  // ─────────────────────────────────────────────

  @override
  Future<void> appearance() async {
    final mode = await choose(context, 'Apariencia', modes.values.toList());

    if (mode != null &&
        await save(
          () =>
              s.data['theme'] = modes.keys.firstWhere((k) => modes[k] == mode),
        ) &&
        mounted) {
      widget.redraw();
    }
  }

  Future<void> openBrandColorSettings() async {
    final selected = await adaptiveModal<String>(
      context,
      BrandColorPicker(selected: brandName(s.data['brandColor'])),
    );

    if (!mounted || selected == null) return;

    if (await save(() {
          s.data['brandColor'] = selected;
        }) &&
        mounted) {
      widget.redraw();
    }
  }

  // ─────────────────────────────────────────────
  // IMPRESIÓN Y COMPROBANTES
  // ─────────────────────────────────────────────

  @override
  Future<void> profile(bool printer) async {
    // La empresa utiliza su propia pantalla.
    if (!printer) {
      await openCompanySettings();
      return;
    }

    final screen = PrinterSettingsScreen(
      printer: Map<String, dynamic>.from(s.data['printer']),
      onSave: (data) => save(() => s.data['printer'] = {...Map<String,dynamic>.from(s.data['printer']), ...data}),
      company: Map<String, dynamic>.from(s.data['company']),
      onSystemTest: (config) => printSystemTest(config, company: Map<String, dynamic>.from(s.data['company'])),
    );
    if (AppLayout.desk(context)) {
      await showDialog<void>(context: context, barrierDismissible: false,
        builder: (ctx) => Dialog(clipBehavior: Clip.antiAlias,
          child: SizedBox(width: 1080, height: MediaQuery.sizeOf(ctx).height * .90, child: screen)));
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => screen));
    }
  }

  // ─────────────────────────────────────────────
  // PANTALLA: MI EMPRESA
  // ─────────────────────────────────────────────

  /// En pantallas amplias el formulario vive dentro del shell principal.
  Widget companySettings() => CompanySettingsScreen(
    company: Map<String, dynamic>.from(s.data['company']),
    embedded: true,
    onSave: _saveCompany,
  );

  Future<bool> _saveCompany(Map<String, dynamic> data) async {
    final ok = await save(() => s.data['company'] = data);
    if (ok && mounted) {
      toast('Se actualizaron los datos de la empresa', tone: NoticeTone.success);
      widget.redraw();
    }
    return ok;
  }

  Future<void> openCompanySettings() async {
    if (AppLayout.desk(context)) {
      go(21);
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => CompanySettingsScreen(
        company: Map<String, dynamic>.from(s.data['company']), onSave: _saveCompany,
      )),
    );
  }

  // ─────────────────────────────────────────────
  // PANTALLA: MÉTODOS DE PAGO
  // ─────────────────────────────────────────────

  Widget paymentSettings() => PaymentMethodsScreen(shop: s, onSave: save, embedded: true);

  Future<void> openPaymentSettings() async {
    if (AppLayout.desk(context)) {
      go(24);
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentMethodsScreen(
          shop: s,
          onSave: (change) => save(change),
        ),
      ),
    );

    if (mounted) {
      widget.redraw();
    }
  }

  // ─────────────────────────────────────────────
  // COPIAS DE SEGURIDAD
  // ─────────────────────────────────────────────

  Future<void> exportLocalBackup() async {
    await run(() async {
      final result = await exportFile(
        'pos-${date()}',
        'json',
        jsonEncode(s.data),
      );

      toast(result);
    });
  }

  Future<void> restoreLocalBackup() async {
    await run(() async {
      final data = await readBackup();

      if (!mounted || data == null) return;

      final confirmed = await confirm(
        '¿Restaurar esta copia?',
        detail: 'Se borran todos los datos actuales de este equipo y se reemplazan con los de la copia.',
        action: 'Restaurar',
        danger: true,
        icon: Icons.restore,
      );

      if (!confirmed || !mounted) return;

      if (await save(() {
            data['revision'] = s.data['revision'];
            s.data = data;
          }) &&
          mounted) {
        cart.clear();
        variableProducts.clear();
        orderDiscount = 0;
        orderNote = '';
        activeQuote = null;

        go(1);
        widget.redraw();
      }
    });
  }

  // ─────────────────────────────────────────────
  // COMPONENTES DE AJUSTES
  // ─────────────────────────────────────────────

  Widget _settingsGroup(List<Widget> items) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 72),
            items[i],
          ],
        ],
      ),
    );
  }

  Widget _setting(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: ToneIcon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  // ─────────────────────────────────────────────
  // PANTALLA PRINCIPAL DE AJUSTES
  // ─────────────────────────────────────────────

  @override
  Widget settings() => sheet('Ajustes', [
    // Los mismos bloques en todos los tamaños: tres columnas en pantallas
    // anchas, dos en medianas y una sola en celular, sin cambiar el orden.
    BlockColumns(spacing: 0, blocks: [
      (5, stack([
    section('Mi cuenta'),
    accountCard(),
    if (licensingEnabled) ListenableBuilder(listenable: LicenseService.instance, builder: (_, _) {
      final (title, detail) = licenseText(LicenseService.instance, s);
      return _settingsGroup([
        _setting(Icons.workspace_premium_outlined, title, detail, () => showLicense(context, s)),
      ]);
    }) else if (!playRelease) _settingsGroup([
      _setting(
        Icons.workspace_premium_outlined,
        'Planes y dispositivos',
        'Modo local · Un dispositivo',
        () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => PlansScreen(repository: PlanUsageRepository(s)),
          ),
        ),
      ),
    ]),
      ])),
      (5, stack([
    section('Mi negocio'),

    _settingsGroup([
      _setting(
        Icons.business_outlined,
        'Datos del negocio',
        '${s.data['company']['name']}',
        openCompanySettings,
      ),

      _setting(
        Icons.payments_outlined,
        'Métodos de pago',
        'Efectivo, Yape, Plin y otros',
        openPaymentSettings,
      ),

      _setting(
        Icons.people_outline,
        'Usuarios y vendedores',
        '${s.rows('staff').length} usuarios registrados',
        () => go(23),
      ),

      _setting(
        Icons.print_outlined,
        'Impresión y comprobantes',
        '${s.data['printer']['paper']} · ${s.data['printer']['link'] ?? 'Sistema'}',
        () => profile(true),
      ),
    ]),
      ])),
      (2, stack([
    section('Catálogo'),
    _settingsGroup([
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.menu_book_outlined),
        title: const Text('Catálogo: solo con stock'),
        subtitle: const Text('No incluye en el PDF los productos agotados.'),
        value: s.catalogStockOnly,
        onChanged: (value) async {
          await save(() => s.data['catalogStockOnly'] = value);
        },
      ),
    ]),
      ])),
      (6, stack([
    section('Productos e inventario'),

    _settingsGroup([
      _setting(Icons.layers_outlined, 'Variantes', 'Activar tipos individualmente', () => go(19)),
      _setting(
        Icons.qr_code_2,
        'Códigos de barras y etiquetas',
        'Buscar, seleccionar e imprimir por categoría',
        barcodeCenter,
      ),
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.local_shipping_outlined),
        title: const Text('Proveedores'),
        subtitle: const Text('Registro opcional de abastecimiento'),
        value: s.suppliersEnabled,
        onChanged: (v) async {
          if (await save(() => s.data['suppliersEnabled'] = v) && mounted) widget.redraw();
        },
      ),

      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.account_tree_outlined),
        title: const Text('Subcategorías'),
        subtitle: const Text(
          'Habilitar subcategorías en productos y categorías',
        ),
        value: s.subcategoriesEnabled,
        onChanged: (value) async {
          if (await save(() {
                s.data['subcategoriesEnabled'] = value;
              }) &&
              mounted) {
            widget.redraw();
          }
        },
      ),

      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.inventory_2_outlined),
        title: const Text('Lotes y vencimientos'),
        subtitle: const Text('Configura cada producto desde Inventario.'),
        value: s.data['lotsEnabled'] == true,
        onChanged: (value) async {
          if (await save(() {
                s.setLotsEnabled(value);
              }) &&
              mounted) {
            widget.redraw();
          }
        },
      ),
    ]),
      ])),
      (2, stack([
    section('Documentos'),
    _settingsGroup([
      ListTile(
        leading: const ToneIcon(Icons.picture_as_pdf_outlined),
        title: const Text('Exportación PDF'),
        subtitle: Text(AppFeatures.pdfAvailable
            ? 'Generación, descarga e impresión habilitadas'
            : AppFeatures.pdfUnavailable),
        trailing: Icon(AppFeatures.pdfAvailable
            ? Icons.check_circle_outline : Icons.lock_outline),
      ),
    ]),
      ])),
      (4, stack([
    section('Preferencias'),

    _settingsGroup([
      _setting(
        Icons.dark_mode_outlined,
        'Tema',
        modes[s.data['theme']] ?? 'Sistema',
        appearance,
      ),

      _setting(
        Icons.palette_outlined,
        'Color de la aplicación',
        brandName(s.data['brandColor']),
        openBrandColorSettings,
      ),
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.notifications_outlined),
        title: const Text('Avisos de inventario'),
        subtitle: const Text('Al momento y un resumen cada mañana, aunque la app esté cerrada.'),
        value: s.data['stockNotices'] != false,
        onChanged: (value) => save(() => s.data['stockNotices'] = value),
      ),
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: const ToneIcon(Icons.volume_up_outlined),
        title: const Text('Sonidos de venta'),
        subtitle: const Text('Al agregar, escanear y cobrar.'),
        value: s.data['soundsEnabled'] != false,
        onChanged: (value) async {
          if (!await save(() => s.data['soundsEnabled'] = value)) return;
          Sounds.enabled = value;
          Sounds.play(AppSound.add);
        },
      ),
    ]),

    PhotoSettingsCard(
      multiple: s.data['multiplePhotosEnabled'] == true,
      onMultipleChanged: (value) => save(() {
        s.data['multiplePhotosEnabled'] = value;
      }),
      onOpenStudio: () => go(17),
    ),
      ])),
      (6, stack([
    section('Datos y seguridad'),

    _settingsGroup([
      _setting(
        Icons.privacy_tip_outlined,
        'Política de privacidad',
        'Datos, permisos y contacto',
        () => openPrivacy(context),
      ),
    ]),

    realtimeCard(),

    panel([
      section('Copia de seguridad'),

      const Text(
        'La copia incluye información de clientes y ventas. '
        'Guárdala en un lugar privado.',
      ),

      action('Exportar copia JSON', Icons.download, exportLocalBackup),

      OutlinedButton(
        onPressed: restoreLocalBackup,
        child: const Text('Restaurar copia'),
      ),
    ]),
      ])),
      (2, stack([
    section('Ayuda'),

    _settingsGroup([
      _setting(Icons.play_circle_outline, 'Aprende con Cajito', 'Practica una venta en un minuto',
        () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (page) =>
          TutorialScreen(onDone: () => Navigator.pop(page))))),
      _setting(
        Icons.help_outline,
        'Guía de Cajazo',
        'Conoce las funciones',
        () => showDialog<void>(
          context: context,
          builder: (_) => const PosGuide(),
        ),
      ),
    ]),
      ])),
    ]),
  ]);
}
