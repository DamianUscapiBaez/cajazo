// GUÍA DE MANTENIMIENTO: Coordina el menú, la pantalla activa y el guardado. content() elige qué pantalla mostrar; go() cambia la página; save() llama a Shop.commit.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:runia/runia.dart' show RuniaStatus;

import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/widgets/mobile_navbar.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart' show date;
import 'package:pos_pro/features/account/widgets/account.dart';
import 'package:pos_pro/features/barcodes/screens/barcode_center.dart';
import 'package:pos_pro/features/brands/screens/brands_screen.dart';
import 'package:pos_pro/features/cash/screens/register.dart';
import 'package:pos_pro/features/catalog/screens/catalog_settings.dart';
import 'package:pos_pro/features/catalog/services/public_catalog.dart';
import 'package:pos_pro/features/categories/screens/categories_screen.dart';
import 'package:pos_pro/features/credit/screens/debts.dart';
import 'package:pos_pro/features/credit/screens/quotes.dart';
import 'package:pos_pro/features/dashboard/screens/dashboard.dart';
import 'package:pos_pro/features/directories/screens/directories.dart';
import 'package:pos_pro/features/inventory/screens/history.dart';
import 'package:pos_pro/features/photos/services/photo_studio.dart';
import 'package:pos_pro/features/products/services/import_export.dart';
import 'package:pos_pro/features/products/services/product_management.dart';
import 'package:pos_pro/features/products/services/scanner_actions.dart';
import 'package:pos_pro/features/reports/screens/reports.dart';
import 'package:pos_pro/features/sales/screens/sales.dart';
import 'package:pos_pro/features/sales/screens/sales_history.dart';
import 'package:pos_pro/features/sales/widgets/pending_payments.dart';
import 'package:pos_pro/features/settings/screens/settings.dart';
import 'package:pos_pro/features/shipping/screens/shipping_labels.dart';
import 'package:pos_pro/features/units/screens/units_screen.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/services/notifications/stock_alerts.dart';
import 'package:pos_pro/services/payments/payment_watch.dart';
import 'package:pos_pro/services/photos/photo_queue.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';
import 'package:pos_pro/services/sync/app_update.dart';
import 'package:pos_pro/services/sync/live_events.dart';
import 'package:pos_pro/services/sync/widgets/realtime.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/forms.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

import 'app_features.dart';
import 'menu.dart';
import 'widgets/cajita_tour.dart';
import 'widgets/update_sheet.dart';
import 'widgets/side_nav.dart';
import 'workspace_state.dart';

export 'menu.dart' show menu;

class PosShell extends WorkspaceShell {
  /// Cajita recibe a quien empieza.
  final bool welcome;
  const PosShell(super.shop, super.redraw, {super.key, this.welcome = false});
  @override
  State<WorkspaceShell> createState() => _Home();
}

class _Home extends WorkspaceState
    with
        WidgetsBindingObserver,
        AccountsModule,
        BarcodesModule,
        RegisterModule,
        CatalogSettingsModule,
        PublicCatalogModule,
        DebtsModule,
        ProToolsModule,
        DashboardModule,
        DirectoriesModule,
        InventoryHistoryModule,
        StudioModule,
        ImportExportModule,
        ProductsModule,
        ScannerActionsModule,
        ReportsModule,
        SalesModule,
        SalesHistoryModule,
        SettingsModule,
        ShippingLabelsModule,
        RealtimeUIModule,
        FormsModule {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    photos = PhotoQueue(s);
    live = LiveEvents(s);
    // En una práctica no hay avisos, copias, pagos ni licencia.
    if (s.isPractice) return;
    unawaited(run(photos.load));
    live.start();
    _stock; // Lo que ya estaba bajo al abrir no se vuelve a avisar.
    _planCopy();
    unawaited(_payments.start());
    _tour = (widget as PosShell).welcome && needsTour(s) ? 0 : null;
    unawaited(_checkLicense());
    if (licensingEnabled) _updateTimer = Timer(const Duration(seconds: 4), _lookForUpdate);
  }

  /// Parada del recorrido de Cajita. Nulo: no está en pantalla.
  int? _tour;
  final _app = GlobalKey();

  @override
  void startTour() => _moveTour(0);

  void _moveTour(int stop) {
    if (busy) return;
    _tour = stop;
    go(tourStops[stop].page);
    refresh();
  }

  Future<void> _endTour({bool create = false}) async {
    _tour = null;
    go(create ? 3 : 1);
    refresh();
    if (s.data['tutorialSeen'] != true) await save(() => s.data['tutorialSeen'] = true);
    if (create && mounted) await editProduct();
  }

  Timer? _updateTimer;
  static String _warned = '';

  /// Empieza o renueva la licencia y avisa, una vez al día, si está por terminar.
  Future<void> _checkLicense() async {
    final service = LicenseService.instance;
    final had = service.license.status;
    await service.start(s, save);
    if (mounted && had != RuniaStatus.none && had != RuniaStatus.active &&
        service.license.status == RuniaStatus.active) {
      return showNotice(context, 'Tu plan ya está activo', tone: NoticeTone.success);
    }
    final left = service.license.daysLeft;
    final soon = service.license.status != RuniaStatus.none &&
        (!service.license.canOperate || (left != null && left <= 3));
    if (!mounted || !soon || _warned == date()) return;
    _warned = date();
    // Terminó la prueba o el plan: se muestran los planes sin esperar a que venda.
    if (service.isFree(s) && s.workspace != 'local' && page == 1 && !busy && cart.isEmpty &&
        _tour == null && ModalRoute.of(context)?.isCurrent == true) {
      return showLicense(context, s);
    }
    final (title, detail) = licenseText(service, s);
    showNotice(context, service.license.canOperate ? '$title. $detail' : title,
      action: SnackBarAction(label: 'Ver', onPressed: () {
        if (mounted) unawaited(showLicense(context, s));
      }));
  }

  /// Yape y Plin que llegan mientras se usa cualquier otra pantalla.
  late final PaymentWatch _payments = PaymentWatch((fresh) {
    if (!mounted) return;
    Sounds.play(AppSound.scan);
    showNotice(context, arrivalMessage(fresh), tone: NoticeTone.success,
      action: SnackBarAction(label: 'Ver', onPressed: () {
        if (mounted) unawaited(showPendingPayments(context, _payments));
      }));
  })..addListener(() { if (mounted) setState(() {}); });

  /// Una vez al día y nunca en medio de una venta.
  Future<void> _lookForUpdate() async {
    final day = date();
    if (s.data['updateAsked'] == '$appBuild $day') return;
    bool free() => mounted && !busy && page == 1 && cart.isEmpty && ModalRoute.of(context)?.isCurrent == true;
    if (!free()) return; // Antes de preguntar: Runia solo se consulta una vez al día.
    final update = await findUpdate();
    if (update == null || !free() || !mounted) return;
    // Solo recuerda que ya preguntó; no hace falta esperar a que se guarde.
    s.data['updateAsked'] = '$appBuild $day';
    await showUpdateSheet(context, update);
  }

  late final _stock = StockAlerts(s, _openStock);

  /// Desde un aviso: reponer ese producto o ver el inventario.
  void _openStock(String code) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || busy) return;
    final product = code.isEmpty ? null : s.product(code);
    if (product == null) {
      go(3);
    } else {
      unawaited(stockMovement(product, direction: 'Entrada'));
    }
  });
  Timer? _copyTimer;
  bool _copying = false;

  /// Copia en la cuenta, en un momento sin uso y sin molestar si no hay Internet.
  void _planCopy() {
    if (cloudUser == null || s.data['cloudCopy'] != true) return;
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(seconds: 20), () => _copyNow(cloudCopyEvery));
  }

  /// Guarda lo pendiente si ya pasó [every]. Si no, lo deja programado para
  /// que ningún cambio espere a que alguien vuelva a tocar la app.
  Future<void> _copyNow(Duration every) async {
    if (!mounted || cloudUser == null || !cloudCopyPending(s.data)) return;
    if (_copying || busy || !cloudCopyDue(s.data, DateTime.now(), every: every)) {
      _retryCopy();
      return;
    }
    _copying = true;
    try {
      await saveCloudCopy(s);
    } on CloudCopyConflict {
      return; // Lo decide la persona en Ajustes; insistir no lo resuelve.
    } catch (_) { /* Sin Internet: se reintenta. */ } finally {
      _copying = false;
    }
    if (mounted && cloudCopyPending(s.data)) _retryCopy();
  }

  void _retryCopy() {
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(minutes: 1), () => _copyNow(cloudCopyEvery));
  }

  /// Ajusta la prioridad del procesamiento fotográfico según la pantalla activa.
  void _priority() =>
      photos.setAllowed(foreground && !busy && !cashRouteActive && page != 1 && page != 8);

  @override
  void didHaveMemoryPressure() => clearPhotoCache();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    _priority();
    if (s.isPractice) return;
    if (foreground) {
      unawaited(live.flush());
      unawaited(_payments.start());
      unawaited(_checkLicense());
      _planCopy();
      if (_ownerPages.contains(page) && _tour == null && OwnerPin.instance.needed) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        go(1);
      }
    } else if (state == AppLifecycleState.paused) {
      _payments.stop();
      // Al salir de la app se guarda lo último, sin esperar el intervalo completo.
      unawaited(_copyNow(const Duration(minutes: 1)));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _copyTimer?.cancel();
    _updateTimer?.cancel();
    _payments.dispose();
    photos.dispose();
    live.dispose();
    super.dispose();
  }

  @override
  void refresh() => setState(() {});

  // La sesión de venta vive en WorkspaceState, no en una pantalla temporal.
  bool get _mobile => !AppLayout.desk(context);
  /// Muestran ganancias o cambian la configuración: con PIN, solo el dueño.
  static const _ownerPages = [0, 11, 13, 17, 19, 20, 21, 23, 24];

  Future<void> _goWithPin(int n) async {
    if (await ownerAccess(context) && mounted) go(n);
  }

  static const _settingsChildren = [17, 19, 20, 21, 23, 24];
  bool _fromSettings = false;

  @override
  void go(int n) {
    if (busy || !mounted) return;
    if (n == 2) n = 3;
    if (n < 0 || n >= menu.length || n == page) return;
    if (_ownerPages.contains(n) && !s.isPractice && _tour == null && OwnerPin.instance.needed) {
      unawaited(_goWithPin(n));
      return;
    }
    // Un solo módulo activo; únicamente los hijos de Ajustes conservan su padre.
    _fromSettings = n != 13 && _settingsChildren.contains(n) &&
        (page == 13 || _fromSettings);
    page = n;
    OwnerPin.instance.inside = _ownerPages.contains(n);
    productLimit = 12;
    query = '';
    category = '';
    sku = '';
    _priority();
    refresh();
  }

  void back() {
    if (busy) return;
    // Kardex se abre desde Inventario y vuelve ahí.
    go(_fromSettings ? 13 : page == 6 ? 3 : 1);
  }

  @override
  void toast(String msg, {NoticeTone? tone}) {
    if (mounted) showNotice(context, msg, tone: tone);
  }

  String _eventForPage(int p) => switch (p) {
    1 => 'sale.changed',
    2 || 3 || 6 || 7 || 14 || 20 => 'stock.changed',
    8 || 15 || 16 => 'cash.changed',
    17 => 'photo.changed',
    _ => 'business.changed',
  };

  @override
  Future<bool> save(void Function() edit) async {
    if (busy) return false;
    busy = true;
    _priority();
    refresh();
    try {
      await s.commit(edit, event: _eventForPage(cashRouteActive ? 8 : page));
      unawaited(live.flush());
      if (!s.isPractice) _stock.check();
      _planCopy();
      return true;
    } catch (e) {
      toast('Sin guardar · ${errorText(e)}');
      return false;
    } finally {
      busy = false;
      if (mounted) {
        _priority();
        refresh();
      }
    }
  }

  @override
  Future<void> run(Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      toast('No se pudo completar · ${errorText(e)}');
    }
  }

  /// Selecciona el módulo que se muestra en la navegación principal.
  Widget content() => switch (page) {
    0 => dashboard(),
    1 => salePage(),
    2 => products(),
    3 => products(inventory: true),
    4 => CategoriesScreen(repo: ClassificationRepository(s, save)),
    5 => BrandsScreen(repo: ClassificationRepository(s, save)),
    6 => history(false),
    7 => history(true),
    8 => register(),
    9 => directory('customers'),
    10 => directory('suppliers'),
    11 => reports(),
    12 => catalog(),
    13 => settings(),
    14 => Column(children: [
      PendingPaymentsTile(watch: _payments),
      Expanded(child: products(alert: true)),
    ]),
    15 => quotesPage(),
    16 => debtsPage(),
    17 => studioPage(),
    18 => shippingLabelsPage(),
    19 => VariantSettingsScreen(
      shop: s,
      onSave: save,
      onBack: () => _mobile ? back() : go(13),
    ),
    20 => UnitsScreen(repo: ClassificationRepository(s, save)),
    21 => companySettings(),
    22 => salesHistory(),
    23 => directory('staff'),
    24 => paymentSettings(),
    _ => dashboard(),
  };

  @override
  void more() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    sheetAnimationStyle: quickSheet,
    builder: (ctx) => SafeArea(
      child: FractionallySizedBox(
        heightFactor: .80,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('Menú', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),

            // Caja, Historial e Inventario tienen acceso directo; Kardex vive en Inventario.
            for (final item in const [
              (4, 'Categorías', 'Organización de productos'),
              (5, 'Marcas', 'Administrar marcas de productos'),
              (15, 'Cotizaciones', 'Presupuestos de venta'),
              (16, 'Por cobrar', 'Créditos y abonos'),
              (9, 'Clientes', 'Contactos y cuentas'),
              (10, 'Proveedores', 'Contactos de abastecimiento'),
              (12, 'Catálogo', 'Comparte tus productos en PDF'),
              (18, 'Rótulos', 'Etiquetas de envío'),
              (0, 'Resumen', 'Indicadores del negocio'),
              (11, 'Reportes', 'Análisis de ventas'),
            ])
              if ((item.$1 != 10 || s.suppliersEnabled) && (item.$1 != 12 || s.catalogEnabled))
                ListTile(
                  leading: ToneIcon(menu[item.$1].$2, tone: menuTone(item.$1)),
                  title: Text(item.$2),
                  subtitle: Text(item.$3),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    go(item.$1);
                  },
                ),
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    Sounds.enabled = s.data['soundsEnabled'] != false;
    final width = MediaQuery.sizeOf(context).width;
    final wide = AppLayout.desk(context);
    final full = AppLayout.desk(context, 1180);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final count = s.alerts.length + _payments.pending.length;
    final companyMap = s.data['company'] as Map?;
    final companyName = '${companyMap?['name'] ?? ''}'.trim();

    // El toldo cruza toda la pantalla, en celular, tablet y web.
    final bar = Theme.of(context).appBarTheme;
    final barColor = colors.primaryFixed;
    const barInk = Colors.white;
    final overlay =
        SystemUiOverlayStyle.light
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: colors.surface,
              systemNavigationBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
            );

    return PopScope(
      canPop: page == 1 && !busy && _tour == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || busy) return;
        final stop = _tour;
        if (stop == null) return back();
        stop == 0 ? unawaited(_endTour()) : _moveTour(stop - 1);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: AbsorbPointer(
          absorbing: busy,
          // El menú ocupa todo el alto; la pantalla vive a su derecha.
          child: Stack(children: [
            Material(key: _app,
            color: colors.surface,
            child: Row(children: [
              if (wide)
                SideNav(
                  page: page,
                  expanded: full,
                  hidden: {if (!s.suppliersEnabled) 10, if (!s.catalogEnabled) 12},
                  onNavigate: go,
                ),
              Expanded(child: MediaQuery.removePadding(
                context: context,
                removeLeft: wide,
                child: Scaffold(
            appBar: AppBar(
              leading: page != 1 && (!wide || const [12, 13, 19, 20, 21, 23, 24].contains(page))
                  ? BackButton(onPressed: back) : null,
              systemOverlayStyle: overlay,
              backgroundColor: barColor,
              foregroundColor: barInk,
              shape: AwningShape.of(context),
              scrolledUnderElevation: 0,
              toolbarHeight: 60,
              titleSpacing: wide ? 24 : 12,
              title: Row(
                children: [
                  if (!wide && page == 1 && width >= 360) ...[
                    const CajitaMark(size: 36, onBar: true),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          page == 1 ? 'Punto de venta' : menu[page].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: bar.titleTextStyle?.copyWith(color: barInk),
                        ),
                        if (companyName.isNotEmpty &&
                            MediaQuery.textScalerOf(context).scale(12) < 17)
                          Text(
                            companyName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              // Sin esto hereda la letra gruesa del título.
                              fontFamily: 'Inter',
                              fontSize: 12,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w700,
                              color: barInk,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                if (wide)
                  IconButton(
                    onPressed: scanAction,
                    tooltip: 'Escanear',
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                IconButton(
                  tooltip: 'Apariencia',
                  onPressed: appearance,
                  icon: Icon(
                    dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  ),
                ),
                IconButton(
                  tooltip: 'Alertas',
                  onPressed: () => go(14),
                  icon: Badge.count(
                    count: count,
                    isLabelVisible: count > 0,
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                ),
                IconButton(
                  tooltip: 'Ajustes',
                  onPressed: () => go(13),
                  icon: Badge(
                    isLabelVisible: cloudUser != null,
                    smallSize: 8,
                    backgroundColor: barInk,
                    child: const Icon(Icons.manage_accounts_outlined),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
            // El contenido se desliza por detrás de los flecos del toldo.
            body: SafeArea(
              minimum: const EdgeInsets.only(top: 8),
              child: PageEnter(key: ValueKey(page), child: content()),
            ),
            bottomNavigationBar: wide || !MobileNavbar.pages.contains(page)
                ? null
                : MobileNavbar(
                    page: page,
                    onNavigate: go,
                    onScan: scanSale,
                    onMore: more,
                  ),
                ),
              )),
            ]),
          ),
            if (_tour case final stop?) Positioned.fill(child: CajitaTour(index: stop, app: _app,
              trialDays: LicenseService.instance.license.status == RuniaStatus.trial
                  ? LicenseService.instance.license.daysLeft : null,
              onMove: _moveTour, onClose: _endTour,
              onFirstProduct: () => _endTour(create: true))),
          ]),
        ),
      ),
    );
  }
}
