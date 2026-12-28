// Cajito recibe a quien empieza y le enseña a vender con un ejemplo. Nada de lo
// que se toca aquí se guarda: ni producto, ni venta, ni caja.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart' show money;
import 'package:pos_pro/services/voice/voice.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/cajito.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

enum _Step { hello, product, sell, charge, done }

/// Lo que dice Cajito: una sola frase corta por paso.
const _lines = {
  _Step.hello: 'Hola, soy Cajito. Te enseño a vender en un minuto.',
  _Step.product: 'Esta es una gaseosa de ejemplo. Toca Guardar.',
  _Step.sell: 'Te piden una gaseosa. Tócala.',
  _Step.charge: 'Muy bien. Ahora toca Cobrar.',
  _Step.done: 'Así de fácil se vende.',
};
const _name = 'Gaseosa personal', _cost = 180, _price = 250;

class TutorialScreen extends StatefulWidget {
  /// Días de prueba que quedan. Nulo si no hay prueba que anunciar.
  final int? trialDays;
  final VoidCallback onDone;
  const TutorialScreen({super.key, this.trialDays, required this.onDone});
  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  _Step step = _Step.hello;
  bool voice = true;

  @override
  void initState() {
    super.initState();
    speak(_lines[step]!);
  }

  @override
  void dispose() {
    hush();
    super.dispose();
  }

  void go(_Step next) {
    setState(() => step = next);
    if (voice) speak(_lines[next]!);
  }

  void toggleVoice() {
    setState(() => voice = !voice);
    voice ? speak(_lines[step]!) : hush();
  }

  @override
  Widget build(BuildContext context) => switch (step) {
    _Step.hello => _hello(context),
    _Step.done => _done(context),
    _ => _practice(context),
  };

  /// Página de color con Cajito: contenido arriba y botones al alcance del pulgar.
  Widget _poster({required CajitoMood mood, required String title,
      required List<Widget> content, required List<Widget> actions}) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(backgroundColor: cs.primaryFixed, body: SafeArea(child: LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(child: Center(child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight, maxWidth: 460),
          child: Padding(padding: const EdgeInsets.fromLTRB(28, 32, 28, 24), child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(children: [
              Cajito(width: (box.maxHeight * .24).clamp(110.0, 200.0), mood: mood),
              const SizedBox(height: 28),
              Text(title, textAlign: TextAlign.center,
                style: displayType(34, color: cs.onPrimaryFixed, height: 1.08)),
              const SizedBox(height: 12),
              ...content,
            ]),
            Padding(padding: const EdgeInsets.only(top: 32), child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: actions)),
          ]))))))));
  }

  TextStyle _big(Color color) => TextStyle(fontSize: 18, height: 1.4, color: color);

  Widget _hello(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onPrimaryFixed;
    final days = widget.trialDays;
    return _poster(mood: CajitoMood.hello, title: 'Hola, soy Cajito', content: [
      Text('Te enseño a vender en un minuto.', textAlign: TextAlign.center, style: _big(ink)),
      if (days != null) ...[
        const SizedBox(height: 24),
        TrialCard(days: days),
      ],
    ], actions: [
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(58), textStyle: displayType(19, height: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md))),
        onPressed: () => go(_Step.product), child: const Text('Enséñame')),
      const SizedBox(height: 8),
      TextButton(style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size.fromHeight(48)),
        onPressed: widget.onDone, child: const Text('Ahora no')),
    ]);
  }

  Widget _done(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onPrimaryFixed;
    Widget row(String label, int amount, double size) => Row(children: [
      Expanded(child: Text(label, style: _big(Colors.white))),
      Text(money(amount), style: displayType(size, color: Colors.white)),
    ]);
    return _poster(mood: CajitoMood.happy, title: 'Así de fácil se vende', content: [
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(
          color: ink, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Column(children: [
          row('Vendiste', _price, 22), const SizedBox(height: 8), row('Ganaste', _price - _cost, 32),
        ])),
      const SizedBox(height: 16),
      Text('Fue una práctica: no se guardó nada.', textAlign: TextAlign.center, style: _big(ink)),
    ], actions: [
      ChargeButton(label: 'Empezar a vender', onPressed: widget.onDone),
      const SizedBox(height: 8),
      TextButton(style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size.fromHeight(48)),
        onPressed: () => go(_Step.product), child: const Text('Repetir la práctica')),
    ]);
  }

  Widget _practice(BuildContext context) {
    final selling = step != _Step.product;
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: Text(selling ? 'Vender' : 'Nuevo producto')),
      body: SafeArea(child: Column(children: [
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
            child: selling ? _sale(context) : _product(context))))),
        _coach(context),
      ])));
  }

  Widget _field(String label, String value) => InputDecorator(
    decoration: InputDecoration(labelText: label),
    child: Text(value, style: const TextStyle(fontSize: 17)));

  Widget _product(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _field('Nombre', _name),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: _field('Te costó', money(_cost))),
        const SizedBox(width: 12),
        Expanded(child: _field('Lo vendes a', money(_price))),
      ]),
      const SizedBox(height: 16),
      Text('Ganas ${money(_price - _cost)} por cada una',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: cs.primary)),
      const SizedBox(height: 28),
      TouchHere(child: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56),
          textStyle: displayType(18, height: 1.2)),
        onPressed: () => go(_Step.sell), child: const Text('Guardar'))),
    ]);
  }

  Widget _sale(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme;
    final added = step == _Step.charge;
    final tile = Material(color: cs.surface, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: cs.outlineVariant)),
      child: InkWell(onTap: added ? null : () => go(_Step.charge),
        child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          const ToneIcon(Icons.local_drink_outlined, size: 64),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_name, style: theme.textTheme.titleMedium),
            Text(money(_price), style: displayType(22, color: cs.primary)),
          ])),
        ]))));
    final charge = ChargeButton(label: 'Cobrar ${money(added ? _price : 0)}',
      onPressed: added ? () => go(_Step.done) : null);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      added ? tile : TouchHere(child: tile),
      const SizedBox(height: 28),
      Text(added ? '1 $_name' : 'Todavía no hay productos',
        style: TextStyle(fontSize: 17, color: cs.onSurfaceVariant)),
      const SizedBox(height: 16),
      added ? TouchHere(child: charge) : charge,
    ]);
  }

  Widget _coach(BuildContext context) {
    final cs = Theme.of(context).colorScheme, ink = cs.onPrimaryFixed;
    final link = TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(48, 48));
    return Container(width: double.infinity, color: cs.primaryFixed,
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Cajito(width: 76, mood: CajitoMood.pointing),
            const SizedBox(width: 16),
            Expanded(child: Semantics(liveRegion: true, child: Text(_lines[step]!, style: TextStyle(
              fontSize: 20, height: 1.3, fontWeight: FontWeight.w700, color: ink)))),
          ]),
          Row(children: [
            if (hasVoice) ...[
              TextButton.icon(style: link, onPressed: () => speak(_lines[step]!),
                icon: const Icon(Icons.replay), label: const Text('Repetir')),
              IconButton(color: ink, tooltip: voice ? 'Callar a Cajito' : 'Escuchar a Cajito',
                onPressed: toggleVoice, icon: Icon(voice ? Icons.volume_up_outlined : Icons.volume_off_outlined)),
            ],
            const Spacer(),
            TextButton(style: link, onPressed: widget.onDone, child: const Text('Saltar')),
          ]),
        ]))));
  }
}

/// «15 días gratis», con el número como protagonista.
class TrialCard extends StatelessWidget {
  final int days;
  const TrialCard({super.key, required this.days});

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onPrimaryFixed;
    return Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(children: [
        Text('$days', style: displayType(52, color: ink, height: 1)),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(days == 1 ? 'día gratis' : 'días gratis', style: displayType(20, color: ink, height: 1.2)),
          const SizedBox(height: 2),
          Text('Todo completo y sin Internet', style: TextStyle(fontSize: 15, height: 1.3, color: ink)),
        ])),
      ]));
  }
}

/// Aro y mano que señalan dónde tocar.
class TouchHere extends StatefulWidget {
  final Widget child;
  const TouchHere({super.key, required this.child});
  @override
  State<TouchHere> createState() => _TouchHereState();
}

class _TouchHereState extends State<TouchHere> with SingleTickerProviderStateMixin {
  late final AnimationController _move =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.stop();
    } else if (!_move.isAnimating) {
      _move.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(clipBehavior: Clip.none, children: [
      Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.md + 8),
          border: Border.all(color: cs.onSurface, width: 3)), child: widget.child),
      Positioned(right: 20, bottom: -26, child: IgnorePointer(child: ExcludeSemantics(
        child: AnimatedBuilder(animation: _move,
          builder: (_, hand) => Transform.translate(offset: Offset(0, _move.value * 10), child: hand),
          child: Icon(Icons.touch_app, size: 46, color: cs.onSurface,
            shadows: [Shadow(color: cs.surface, blurRadius: 6)]))))),
    ]);
  }
}
