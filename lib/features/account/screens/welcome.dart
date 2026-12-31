// GUÍA DE MANTENIMIENTO: Interfaz del módulo account. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajita | Acceso, registro, modo invitado y guía visual inicial.
import 'dart:math' as math;

import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/features/settings/screens/privacy_screen.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/cajita.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

Future<void> emailLogin(BuildContext context) async {
  if (cloud == null) {
    showNotice(context, 'Las cuentas no están disponibles en esta versión.');
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => const _EmailAccess(),
  );
}

class _EmailAccess extends StatefulWidget {
  const _EmailAccess();
  @override
  State<_EmailAccess> createState() => _EmailAccessState();
}

class _EmailAccessState extends State<_EmailAccess> {
  final formKey = GlobalKey<FormState>();
  final email = TextEditingController(), password = TextEditingController();
  bool newAccount = false, busy = false, hidden = true;
  String? message;
  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (newAccount) {
        final result = await cloud!.auth.signUp(
          email: email.text.trim(),
          password: password.text,
          emailRedirectTo: kIsWeb ? null : 'com.runia.cajazo://auth',
        );
        if (!mounted) return;
        if (result.session == null) {
          setState(
            () => message = 'Revisa tu correo para confirmar la cuenta.',
          );
        } else {
          Navigator.pop(context);
        }
      } else {
        await cloud!.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted)
        setState(
          () => message = 'No fue posible acceder. Verifica el correo, contraseña y conexión.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 450),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: formKey,
          child: stack([
            section(newAccount ? 'Crea tu cuenta' : 'Inicia sesión'),
            TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (v) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '')
                  ? null
                  : 'Correo inválido',
            ),
            TextFormField(
              controller: password,
              obscureText: hidden,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
                  onPressed: () => setState(() => hidden = !hidden),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (v) =>
                  (v ?? '').length < 8 ? 'Usa al menos 8 caracteres' : null,
            ),
            if (message != null) Text(message!),
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(
                busy
                    ? 'Un momento…'
                    : newAccount
                    ? 'Registrarme'
                    : 'Ingresar',
              ),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      newAccount = !newAccount;
                      message = null;
                    }),
              child: Text(
                newAccount ? 'Ya tengo una cuenta' : 'Crear una cuenta',
              ),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// Cajita saluda desde el mostrador de la tienda. Los colores son del dibujo:
/// de noche también se distingue su contorno.
class _Greeting extends StatelessWidget {
  final double height, awning;
  const _Greeting({required this.height, required this.awning});

  @override
  Widget build(BuildContext context) {
    const counter = 8.0;
    // El dibujo mide 120 x 130 y sus pies quedan 6.5 por encima del borde.
    final width = height - awning - counter - 14;
    return SizedBox(height: height, child: ClipRect(child: Stack(clipBehavior: Clip.none, children: [
      const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xff8ad6ff), Color(0xffd8f1ff)])))),
      Positioned(left: 0, right: 0, bottom: counter - width * 6.5 / 120, child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0, end: 1),
          duration: const Duration(milliseconds: 2200),
          // Sube al mostrador y saluda dos veces; después se queda quieta.
          builder: (_, t, _) => Transform.translate(
            offset: Offset(0, width * (1 - Curves.easeOutBack.transform((t / .25).clamp(0.0, 1.0)))),
            child: Cajita(width: width,
              wave: t < .3 ? 0 : math.sin((t - .3) / .7 * 4 * math.pi) * .22))))),
      const Positioned(left: 0, right: 0, bottom: 0, height: counter,
        child: ColoredBox(color: Color(0xff06263f))),
      Positioned(left: 0, right: 0, top: 0, child: StoreAwning(height: awning)),
    ])));
  }
}

class WelcomeScreen extends StatefulWidget {
  final Future<void> Function() onGuest;

  /// Hay cuentas configuradas. Las pruebas lo fijan a mano.
  final bool? online;
  const WelcomeScreen({super.key, required this.onGuest, this.online});
  @override
  State<WelcomeScreen> createState() => _WelcomeState();
}

class _WelcomeState extends State<WelcomeScreen> {
  bool busy = false;
  String? error;
  Future<void> execute(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted)
        setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final online = widget.online ?? cloud != null;
    final muted = theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final size = MediaQuery.sizeOf(context);
    final roomy = size.width >= 600;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _Greeting(
          height: top + (size.height * .40).clamp(170.0, 380.0), awning: top + (size.height * .13).clamp(50.0, 110.0))),
        SliverFillRemaining(hasScrollBody: false, child: SafeArea(top: false,
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Spacer(),
                Text(appName, textAlign: TextAlign.center,
                  style: displayType(56, color: cs.onSurface, height: 1.05)),
                const SizedBox(height: 10),
                Text('Vende, cobra y controla tu stock.', textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 17, color: cs.onSurfaceVariant)),
                const SizedBox(height: 32),
                // En celular el botón queda al alcance del pulgar.
                if (!roomy) const Spacer(),
                if (!online) ChargeButton(label: 'Empezar a vender',
                  onPressed: busy ? null : () => execute(widget.onGuest)),
                // Google y correo aparecen cuando la nube está configurada.
                if (online) ...[
                  GoogleButton(onPressed: busy ? null : () => execute(googleLogin)),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58),
                      textStyle: displayType(18, height: 1.2)),
                    onPressed: busy ? null : () => emailLogin(context),
                    child: const Text('Usar mi correo')),
                  const SizedBox(height: 12),
                  // No necesita Internet ni cuenta: después puede pasar sus datos a una.
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(58),
                      textStyle: displayType(18, height: 1.2)),
                    onPressed: busy ? null : () => execute(widget.onGuest),
                    child: const Text('Entrar como invitado')),
                ],
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, textAlign: TextAlign.center,
                    style: TextStyle(color: cs.error))),
                const SizedBox(height: 16),
                Text(online ? 'Como invitado no necesitas Internet. Tus datos quedan en este equipo.'
                    : 'Sin registro y sin Internet. Tus datos quedan en este equipo.',
                  textAlign: TextAlign.center, style: muted),
                TextButton(
                  onPressed: () => openPrivacy(context),
                  child: const Text('Política de privacidad'),
                ),
                if (roomy) const Spacer(),
              ])))))),
      ])),
    );
  }
}

/// Botón de Google: blanco y con su logo a color, también en modo oscuro.
class GoogleButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const GoogleButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    const line = Color(0xffbfd3e0), ink = Color(0xff06263f);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(58),
        backgroundColor: Colors.white, foregroundColor: ink,
        disabledBackgroundColor: Colors.white,
        disabledForegroundColor: ink.withValues(alpha: .5),
        side: const BorderSide(color: line, width: 1.5),
        shape: const KeyShape(edge: line),
        textStyle: displayType(18, height: 1.2)),
      onPressed: onPressed,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Image.asset('assets/brand/google.png', width: 22, height: 22,
          excludeFromSemantics: true),
        const SizedBox(width: 12),
        const Flexible(child: Text('Continuar con Google')),
      ]));
  }
}

/// Toldo grande de las pantallas de entrada: baja una sola vez al abrir.
class StoreAwning extends StatelessWidget {
  final double height;
  const StoreAwning({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(child: SizedBox(
      height: height, width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: still ? 1 : .45, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (_, open, _) => CustomPaint(painter: _StoreAwning(
          shape: AwningShape.of(context),
          cornice: Theme.of(context).colorScheme.onPrimaryFixed,
          corniceHeight: MediaQuery.paddingOf(context).top + 10, open: open)))));
  }
}

/// El toldo de la tienda en grande: franjas, borde y flecos.
class _StoreAwning extends CustomPainter {
  final AwningShape shape;
  final Color cornice;
  final double corniceHeight, open;
  const _StoreAwning({required this.shape, required this.cornice,
    required this.corniceHeight, required this.open});

  @override
  void paint(Canvas canvas, Size size) {
    // Empieza y termina en el color principal, sea cual sea el ancho.
    final n = (size.width / 176).round().clamp(2, 20) * 4 + 1;
    final w = size.width / n;
    final drop = (w * .55).clamp(10.0, 26.0);
    final bottom = corniceHeight + (size.height - corniceHeight) * open - drop;
    final fold = bottom - drop * 1.3;
    final line = Paint()
      ..color = shape.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < n; i++) {
      final x = w * i;
      final strip = Path()
        ..moveTo(x, 0)
        ..lineTo(x, bottom)
        ..arcToPoint(Offset(x + w, bottom),
          radius: Radius.elliptical(w / 2, drop), clockwise: false)
        ..lineTo(x + w, 0)
        ..close();
      final color = i.isOdd ? Colors.white : i % 4 == 0 ? shape.bright : shape.deep;
      canvas.drawPath(strip, Paint()..color = color);
      if (i.isOdd) canvas.drawPath(strip, line);
    }
    // El doblez separa la tela del faldón.
    canvas.drawRect(Rect.fromLTWH(0, fold, size.width, 3),
      Paint()..color = cornice.withValues(alpha: .16));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, corniceHeight), Paint()..color = cornice);
  }

  @override
  bool shouldRepaint(_StoreAwning old) => old.open != open || old.shape != shape ||
      old.cornice != cornice || old.corniceHeight != corniceHeight;
}
