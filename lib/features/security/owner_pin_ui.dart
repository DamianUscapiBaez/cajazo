// Pantallas del PIN del dueño: teclado, permiso para una acción y bloqueo.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/shared/widgets/cajita.dart';

/// Teclado propio: funciona sobre la pantalla de bloqueo y no deja el número
/// en el teclado del celular.
class PinPad extends StatefulWidget {
  final String title;
  final String? detail;
  final int length;

  /// Devuelve el motivo si no vale, o nulo.
  final Future<String?> Function(String) onDone;
  const PinPad({super.key, required this.title, this.detail, this.length = OwnerPin.length, required this.onDone});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _typed = '';
  String? _error;
  bool _busy = false;

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) {
      _typed = '';
      _error = null;
    }
  }

  Future<void> _add(String digit) async {
    if (_busy || _typed.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() { _typed += digit; _error = null; });
    if (_typed.length < widget.length) return;
    setState(() => _busy = true);
    // Deja pintar el último punto antes de comprobar.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final problem = await widget.onDone(_typed);
    if (!mounted) return;
    setState(() { _busy = false; _typed = ''; _error = problem; });
  }

  void _back() {
    if (!_busy && _typed.isNotEmpty) setState(() => _typed = _typed.substring(0, _typed.length - 1));
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _back();
      return KeyEventResult.handled;
    }
    final digit = event.character;
    if (digit == null || !RegExp(r'^[0-9]$').hasMatch(digit)) return KeyEventResult.ignored;
    _add(digit);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme;
    Widget key(Widget child, VoidCallback? onTap, {String? label}) => Expanded(child: Padding(
      padding: const EdgeInsets.all(5),
      child: Semantics(button: onTap != null, label: label, excludeSemantics: label != null,
        child: Material(color: onTap == null || label != null ? Colors.transparent : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap,
            child: SizedBox(height: 58, child: Center(child: child)))))));
    Widget number(String n) => key(Text(n, style: displayType(24, color: cs.onSurface)), () => _add(n));
    return Focus(autofocus: true, onKeyEvent: _key, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
      if (widget.detail case final detail?) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(detail, textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
      const SizedBox(height: 20),
      Semantics(label: '${_typed.length} de ${widget.length} números', child: Row(
        mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < widget.length; i++) AnimatedContainer(
          duration: const Duration(milliseconds: 120), width: 14, height: 14,
          margin: EdgeInsets.symmetric(horizontal: widget.length > 6 ? 5 : 8),
          decoration: BoxDecoration(shape: BoxShape.circle,
            color: i < _typed.length ? cs.primary : Colors.transparent,
            border: Border.all(color: i < _typed.length ? cs.primary : cs.outline, width: 2))),
      ])),
      SizedBox(height: 50, child: Center(child: Text(_error ?? '', textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: cs.error)))),
      for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
        Row(children: [for (final n in row) number(n)]),
      Row(children: [
        key(const SizedBox.shrink(), null),
        number('0'),
        key(const Icon(Icons.backspace_outlined), _back, label: 'Borrar'),
      ]),
    ]));
  }
}

/// Pide el PIN, o el código si la persona lo olvidó.
class _AskPin extends StatefulWidget {
  final String title;
  final String? detail;
  final VoidCallback onOpen;
  const _AskPin({required this.title, this.detail, required this.onOpen});
  @override
  State<_AskPin> createState() => _AskPinState();
}

class _AskPinState extends State<_AskPin> {
  bool _forgot = false;

  Future<String?> _check(String value) async {
    final pin = OwnerPin.instance;
    final problem = await (_forgot ? pin.recover(value) : pin.verify(value));
    if (problem == null) widget.onOpen();
    return problem;
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    PinPad(title: _forgot ? 'Escribe tu código' : widget.title,
      detail: _forgot ? 'Son los 8 números que anotaste al crear el PIN. El PIN se quita y puedes crear otro.' : widget.detail,
      length: _forgot ? OwnerPin.codeLength : OwnerPin.length, onDone: _check),
    const SizedBox(height: 6),
    TextButton(onPressed: () => setState(() => _forgot = !_forgot),
      child: Text(_forgot ? 'Volver al PIN' : 'Olvidé mi PIN')),
  ]);
}

Widget _dialog(BuildContext context, Widget child) => Dialog(child: ConstrainedBox(
  constraints: const BoxConstraints(maxWidth: 360),
  child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 12), child: child)));

/// Verdadero si no hay PIN, si se escribió hace poco o si ahora es correcto.
///
/// [always]: aunque se haya escrito hace poco, como al sacar una copia.
Future<bool> ownerAccess(BuildContext context, {String? detail, bool always = false}) async {
  if (always ? !OwnerPin.instance.isSet : !OwnerPin.instance.needed) return true;
  return await showDialog<bool>(context: context, builder: (ctx) => _dialog(ctx, _AskPin(
    title: 'PIN del dueño', detail: detail, onOpen: () => Navigator.pop(ctx, true)))) ?? false;
}

/// Crea o cambia el PIN y muestra el código de recuperación.
Future<bool> createOwnerPin(BuildContext context) async {
  if (!await ownerAccess(context) || !context.mounted) return false;
  final pin = await showDialog<String>(context: context,
    builder: (ctx) => _dialog(ctx, _NewPin(onReady: (pin) => Navigator.pop(ctx, pin))));
  if (pin == null) return false;
  final code = await OwnerPin.instance.create(pin);
  if (!context.mounted) return true;
  await showDialog<void>(context: context, barrierDismissible: false, builder: (ctx) => AlertDialog(
    title: const Text('Anota este código'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('Es la única forma de entrar si olvidas el PIN. Guárdalo fuera de este equipo.'),
      const SizedBox(height: 18),
      SelectableText('${code.substring(0, 4)} ${code.substring(4)}', style: displayType(34)),
    ]),
    actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ya lo anoté'))]));
  return true;
}

class _NewPin extends StatefulWidget {
  final ValueChanged<String> onReady;
  const _NewPin({required this.onReady});
  @override
  State<_NewPin> createState() => _NewPinState();
}

class _NewPinState extends State<_NewPin> {
  String? _first;

  @override
  Widget build(BuildContext context) => PinPad(
    title: _first == null ? 'Crea un PIN de 4 números' : 'Repite el PIN',
    detail: _first == null ? 'No uses tu año de nacimiento ni 1234.' : null,
    onDone: (value) async {
      if (_first == null) {
        if (OwnerPin.isWeak(value)) return 'Es muy fácil de adivinar.';
        setState(() => _first = value);
        return null;
      }
      if (_first != value) {
        setState(() => _first = null);
        return null;
      }
      widget.onReady(value);
      return null;
    });
}

/// Tapa toda la aplicación mientras esté bloqueada, también sus ventanas.
class PinGate extends StatefulWidget {
  final Widget child;
  const PinGate({super.key, required this.child});
  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      OwnerPin.instance.leave();
    } else if (state == AppLifecycleState.resumed) {
      OwnerPin.instance.comeBack();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: OwnerPin.instance, builder: (context, _) {
    final locked = OwnerPin.instance.locked;
    return Stack(fit: StackFit.expand, children: [
      ExcludeSemantics(excluding: locked, child: ExcludeFocus(excluding: locked, child: widget.child)),
      if (locked) Material(color: Theme.of(context).colorScheme.surface, child: SafeArea(child: Center(
        child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Cajita(width: 84, mood: CajitaMood.pointing),
            const SizedBox(height: 16),
            _AskPin(title: 'Escribe tu PIN', detail: 'Para abrir $appName', onOpen: () {}),
          ])))))),
    ]);
  });
}
