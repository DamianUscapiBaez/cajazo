// GUÍA DE MANTENIMIENTO: Arranca la aplicación y reúne sus servicios. Empieza aquí si necesitas cambiar el inicio de sesión o la pantalla inicial.
// Cajita | Raíz de composición y arranque.
import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/app/app_features.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/account/screens/business_setup_screen.dart';
import 'package:pos_pro/features/account/screens/welcome.dart';
import 'package:pos_pro/features/catalog/screens/public_catalog_screen.dart';
import 'package:pos_pro/features/learn/practice.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';

import 'app_features.dart';
import 'shell.dart';
import 'theme.dart';

export 'package:pos_pro/features/account/screens/welcome.dart';
export 'package:pos_pro/features/catalog/screens/public_catalog_screen.dart';
export 'package:pos_pro/features/catalog/services/catalog_payload.dart';
export 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
export 'package:pos_pro/services/sync/cloud_connection.dart';
export 'package:pos_pro/shared/components.dart';
export 'package:pos_pro/shared/form_fields.dart';
export 'package:pos_pro/shared/widgets/option_picker.dart';
export 'shell.dart' show menu;
export 'theme.dart';

/// Inicializa Flutter y los servicios; selecciona el catálogo público o la aplicación administrativa.
Future<void> startPosPro() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Flutter reserva 100 MB para imágenes; con fotos de 640 px sobra con menos.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 24 << 20
    ..maximumSize = 200;

  // En producción un fallo de dibujo muestra un aviso legible, no un bloque gris.
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const Material(
      type: MaterialType.transparency,
      child: Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No se pudo mostrar esta sección. Tus datos están guardados.',
          textAlign: TextAlign.center, textDirection: TextDirection.ltr),
      )),
    );
  }

  /// Inicializa Supabase únicamente cuando se proporciona configuración de compilación.
  await initCloud();
  final catalogId = kIsWeb && AppFeatures.webCatalog ? Uri.base.queryParameters['catalog'] : null;
  if (catalogId != null) {
    runApp(
      MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: style(false),
        builder: responsiveText,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('es')],
        home: PublicCatalog(id: catalogId),
      ),
    );
    return;
  }
  runApp(const _Bootstrap());
}

/// No se sustituye ni borra la base si falla una apertura.
class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}
class _BootstrapState extends State<_Bootstrap> {
  late Future<Shop> loading = open();
  Future<Shop> open() async {
    final store = Shop(workspace: cloudUser?.id ?? 'local');
    await store.load();
    if (store.db case final db?) await OwnerPin.instance.load(db);
    return store;
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<Shop>(
    future: loading, builder: (_, snapshot) {
      if (snapshot.hasData) return PosProApp(store: snapshot.data!, showWelcome: true);
      return MaterialApp(title: appName, debugShowCheckedModeBanner: false, theme: style(false), locale: const Locale('es'),
        builder: responsiveText,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('es')],
        home: Scaffold(body: SafeArea(child: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: snapshot.hasError ? Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.storage_outlined, size: 42),
            const SizedBox(height: 12), const Text('No se pudo abrir la base local. No borres tus datos.', textAlign: TextAlign.center),
            const SizedBox(height: 16), FilledButton.icon(
              onPressed: () => setState(() => loading = open()),
              icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
          ]) : const CircularProgressIndicator(),
        )))));
    });
}

/// Widget raíz de la aplicación administrativa.
class PosProApp extends StatefulWidget {
  final Shop? store;
  final bool showWelcome;
  const PosProApp({super.key, this.store, this.showWelcome = false});
  @override
  State<PosProApp> createState() => _App();
}

class _App extends State<PosProApp> with WidgetsBindingObserver {
  late Shop s = widget.store ?? Shop();
  StreamSubscription<AuthState>? auth;
  bool changing = false;
  @override
  void initState() {
    super.initState();
    // Se registra antes que MaterialApp: el botón Atrás pasa primero por aquí.
    WidgetsBinding.instance.addObserver(this);
    if (cloudUser == null) unawaited(PaymentNotices.stopSharing());
    if (cloud != null) {
      auth = cloud!.auth.onAuthStateChange.listen((event) => changeAccount());
    }
  }

  @override
  Future<bool> didPopRoute() async => OwnerPin.instance.locked || PracticeHost.back();

  Future<void> changeAccount() async {
    final id = cloudUser?.id ?? 'local';
    if (id == s.workspace || changing) return;
    setState(() => changing = true);
    // La llave de avisos de pago es de la cuenta anterior.
    unawaited(PaymentNotices.stopSharing());
    try {
      final next = Shop(workspace: id);
      await next.load();
      if (mounted) {
        setState(() => s = next);
      }
    } catch (e) {
      if (mounted) {
        setState(() => cloudError = 'No se pudo abrir la cuenta');
      }
    } finally {
      if (mounted) {
        setState(() => changing = false);
        if (s.workspace != (cloudUser?.id ?? 'local') && cloudError == null) {
          unawaited(changeAccount());
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    key: ValueKey('account-${s.workspace}-$changing'),
    title: appName,
    locale: const Locale('es'),
    debugShowCheckedModeBanner: false,
    theme: style(false, brand: s.data['brandColor']),
    darkTheme: style(true, brand: s.data['brandColor']),
    themeMode: posThemeMode(s.data['theme']),
    builder: (context, child) => responsiveText(context, PinGate(child: PracticeHost(
      app: (shop, redraw, key) => PosShell(shop, redraw, key: key),
      child: child ?? const SizedBox.shrink()))),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('es')],
    home: changing
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : s.workspace != (cloudUser?.id ?? 'local')
        ? const Scaffold(
            body: Center(
              child: Text('No se pudo abrir la cuenta. Reinicia $appName.'),
            ),
          )
        : widget.showWelcome &&
              cloudUser == null &&
              s.data['guestAccepted'] != true
        ? WelcomeScreen(
            onGuest: () async {
              await s.commit(() => s.data['guestAccepted'] = true);
              if (mounted) setState(() {});
            },
          )
        : widget.showWelcome && needsBusinessSetup(s)
        ? BusinessSetupScreen(shop: s, onDone: () => setState(() {}))
        : KeyedSubtree(
            key: ValueKey(s.workspace),
            child: PosShell(s, () => setState(() {}), welcome: widget.showWelcome),
          ),
  );
}
