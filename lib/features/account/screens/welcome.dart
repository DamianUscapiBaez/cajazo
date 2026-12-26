// GUÍA DE MANTENIMIENTO: Interfaz del módulo account. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajazo | Acceso, registro, modo invitado y guía visual inicial.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/error_text.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

Future<void> googleLogin() async {
  if (cloud == null)
    throw StateError('El acceso con Google no está disponible en esta versión.');
  await cloud!.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: kIsWeb ? null : 'com.pospro.pos_pro.mejoras://auth',
    authScreenLaunchMode: kIsWeb
        ? LaunchMode.platformDefault
        : LaunchMode.externalApplication,
  );
}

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
          emailRedirectTo: kIsWeb ? null : 'com.pospro.pos_pro.mejoras://auth',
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

class WelcomeScreen extends StatefulWidget {
  final Future<void> Function() onGuest;
  const WelcomeScreen({super.key, required this.onGuest});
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
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final online = cloud != null;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final guest = ChargeButton(
      label: 'Continuar como invitado',
      onPressed: busy ? null : () => execute(widget.onGuest),
    );
    final accounts = <Widget>[
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: busy || !online ? null : () => execute(googleLogin),
        icon: Text('G', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700,
          color: online ? googleBlue : null)),
        label: const Text('Continuar con Google'),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: busy || !online ? null : () => emailLogin(context),
        icon: const Icon(Icons.mail_outline),
        label: const Text('Entrar o registrarme con correo'),
      ),
    ];
    final access = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('¡Bienvenido!', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text('Empieza a vender en este equipo. No necesitas internet ni crear una cuenta.',
          style: muted),
        const SizedBox(height: 22),
        guest,
        const SizedBox(height: 18),
        Row(children: [
          const Expanded(child: Divider()),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('o usa una cuenta', style: theme.textTheme.bodySmall
              ?.copyWith(color: colors.onSurfaceVariant))),
          const Expanded(child: Divider()),
        ]),
        const SizedBox(height: 14),
        for (final button in accounts)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: button),
        if (!online) Text('Las cuentas en la nube no están disponibles en esta versión.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(error!, style: TextStyle(color: colors.error))),
        if (busy) const Padding(padding: EdgeInsets.only(top: 12),
          child: LinearProgressIndicator()),
        const SizedBox(height: 14),
        Text('Tus datos se guardan solo en este equipo. Exporta una copia desde Ajustes con frecuencia.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
      ],
    );
    final c = RegisterColors.of(context);
    Widget sample(String name, String price) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(name)),
        const SizedBox(width: 12),
        Text(price, style: displayType(15, height: 1.3)),
      ]),
    );
    // Muestra decorativa de una venta; no son datos del negocio.
    final ticket = ExcludeSemantics(child: Transform.rotate(angle: -.035,
      child: SizedBox(width: 290, child: TicketCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min, children: [
            Text('Tu primera venta', style: theme.textTheme.titleLarge),
            const TicketDivider(),
            sample('2 × Café tostado', 'S/ 37.00'),
            sample('6 × Leche evaporada', 'S/ 25.20'),
            sample('1 × Galletas soda', 'S/ 1.50'),
            const TicketDivider(),
            Row(children: [
              const Expanded(child: Text('Total')),
              Text('S/ 63.70', style: displayType(26, height: 1.2)),
            ]),
          ])))));
    Widget logo(double size) => Row(mainAxisSize: MainAxisSize.min, children: [
      CajazoMark(size: size),
      const SizedBox(width: 12),
      Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cajazo', style: displayType(24, color: c.onInk, height: 1.2)),
        Text('Un producto de NURIA', style: TextStyle(fontSize: 12, color: c.muted)),
      ])),
    ]);
    return Scaffold(
      body: LayoutBuilder(builder: (_, b) {
        if (b.maxWidth >= 860) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Material(color: c.ink, child: SafeArea(right: false,
              child: Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(48),
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    logo(44),
                    const SizedBox(height: 40),
                    Text('Tu negocio, a tu ritmo.',
                      style: displayType(46, color: c.onInk, height: 1.08)),
                    const SizedBox(height: 14),
                    Text('Cobra, controla tu stock y cuadra tu caja, con o sin internet.',
                      style: TextStyle(fontSize: 16, height: 1.5, color: c.muted)),
                    const SizedBox(height: 40),
                    Align(child: ticket),
                  ])),
              ))))),
            Expanded(child: SafeArea(left: false, child: Center(child: SingleChildScrollView(
              padding: const EdgeInsets.all(40),
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
                child: access))))),
          ]);
        }
        return SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Material(color: c.ink, child: SafeArea(bottom: false, child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                logo(40),
                const SizedBox(height: 22),
                Text('Tu negocio, a tu ritmo.',
                  style: displayType(32, color: c.onInk, height: 1.12)),
              ])))),
            SafeArea(top: false, child: Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(padding: const EdgeInsets.all(20), child: access)))),
          ]));
      }),
    );
  }
}

/// Personaje gráfico ligero de bienvenida.
class PosMascot extends StatelessWidget {
  const PosMascot({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
    width: 132,
    height: 100,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 108,
          height: 96,
          decoration: BoxDecoration(
            color: cs.primaryContainer.withValues(alpha: .45),
            shape: BoxShape.circle,
          ),
        ),
        Positioned(
          top: 4,
          child: Container(
            width: 5,
            height: 17,
            color: cs.primary,
          ),
        ),
        Positioned(
          top: 0,
          child: CircleAvatar(
            radius: 5,
            backgroundColor: cs.primary,
          ),
        ),
        Container(
          width: 94,
          height: 66,
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: cs.primary, width: 3),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 2; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 9),
                      width: 11,
                      height: 14,
                      decoration: BoxDecoration(
                        color: cs.onSurface,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: 19,
                height: 6,
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: CircleAvatar(
            radius: 15,
            backgroundColor: cs.primaryFixed,
            child: Icon(Icons.check, color: cs.onPrimaryFixed, size: 17),
          ),
        ),
      ],
    ),
  );
  }
}

/// Diálogo de ayuda para el primer uso.
class PosGuide extends StatelessWidget {
  const PosGuide({super.key});
  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Nico, tu asistente de Cajazo',
    icon: Icons.lightbulb_outline,
    maxWidth: 480,
    primary: FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Entendido'),
      ),
    child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.all(12),
            child: const PosMascot(),
          ),
          const SizedBox(height: 18),
          for (final step in [
            (
              '1. Registra tus productos',
              'Añade precio, stock, categoría y código de barras.',
            ),
            (
              '2. Abre caja y cobra',
              'Selecciona tus productos y verifica el medio de pago.',
            ),
            (
              '3. Comparte tu catálogo',
              'Mejora las fotos y envía el PDF a tus clientes.',
            ),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                step.$1,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(step.$2),
            ),
        ],
      ),
  );
}
