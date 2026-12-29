// Aprende con Cajita: lista de temas y lección paso a paso.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/features/learn/lessons.dart';
import 'package:pos_pro/features/learn/practice.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/cajito.dart';

/// Lo que elige la persona: una sección para abrir, o el recorrido completo.
const tourChoice = -1;

/// Practica en la aplicación real, o abre los dibujos si la lección los tiene.
Future<int?> openLesson(BuildContext context, Lesson lesson, {bool canGo = true}) async =>
    lesson.steps.isEmpty ? PracticeHost.of(context)?.start(lesson, canGo: canGo)
        : Navigator.of(context).push<int>(MaterialPageRoute(
            builder: (_) => LessonScreen(lesson: lesson, canGo: canGo)));

/// Devuelve la sección elegida, [tourChoice] o nulo si solo cerró.
Future<int?> openLessons(BuildContext context) =>
    Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => const LessonsScreen()));

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  Future<void> _open(BuildContext context, Lesson lesson) async {
    final page = await openLesson(context, lesson);
    if (page != null && context.mounted) Navigator.pop(context, page);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme, ink = cs.onPrimaryFixed;
    return Scaffold(
      appBar: AppBar(title: const Text('Aprende con Cajita')),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 28, 16, 32), children: [
          Material(color: cs.primaryFixed, borderRadius: BorderRadius.circular(AppRadius.xl),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: () => Navigator.pop(context, tourChoice),
              child: Padding(padding: const EdgeInsets.all(20), child: Row(children: [
                const Cajito(width: 84),
                const SizedBox(width: 18),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Conoce la aplicación', style: displayType(22, color: ink, height: 1.15)),
                  const SizedBox(height: 4),
                  Text('Un paseo por todas las secciones.',
                    style: TextStyle(fontSize: 16, height: 1.35, color: ink)),
                ])),
                Icon(Icons.chevron_right, color: ink),
              ])))),
          const SizedBox(height: 28),
          for (final (title, detail, some) in [
            ('Practica', 'Tocas los botones de verdad, con datos inventados.', lessons.where((l) => l.steps.isEmpty)),
            ('Para saber', 'Se explican en tres pasos.', lessons.where((l) => l.steps.isNotEmpty)),
          ]) ...[
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(detail, style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Card(clipBehavior: Clip.antiAlias, child: Column(children: [
            for (final (i, lesson) in some.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 72),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: ToneIcon(lesson.icon),
                title: Text(lesson.title),
                subtitle: Text(lesson.detail),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, lesson)),
            ],
          ])),
          const SizedBox(height: 28),
          ],
        ])))));
  }
}

class LessonScreen extends StatefulWidget {
  final Lesson lesson;

  /// Falso cuando se abre como ayuda: al terminar solo se cierra.
  final bool canGo;
  const LessonScreen({super.key, required this.lesson, this.canGo = true});
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  final pages = PageController();
  int index = 0;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void move(int to) {
    if (MediaQuery.disableAnimationsOf(context)) return pages.jumpToPage(to);
    pages.animateToPage(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.lesson.steps;
    final last = index == steps.length - 1;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lesson.title)),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 28, 20, 0), child: Semantics(
            label: 'Paso ${index + 1} de ${steps.length}', child: Row(children: [
              for (var i = 0; i < steps.length; i++) Expanded(child: AnimatedContainer(
                duration: const Duration(milliseconds: 200), height: 5,
                margin: EdgeInsets.only(right: i == steps.length - 1 ? 0 : 6),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(3),
                  color: i <= index ? cs.primary : cs.outlineVariant))),
            ]))),
          Expanded(child: PageView(controller: pages, onPageChanged: (i) => setState(() => index = i),
            children: [for (final (i, step) in steps.indexed)
              _LessonPage(step: step, last: i == steps.length - 1)])),
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: Row(children: [
            if (index > 0) ...[
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(72, 52)),
                onPressed: () => move(index - 1), child: const Text('Atrás')),
              const SizedBox(width: 12),
            ],
            Expanded(child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54),
                textStyle: displayType(18, height: 1.2)),
              onPressed: !last ? () => move(index + 1)
                  : () => Navigator.pop(context, widget.canGo ? widget.lesson.page : null),
              child: Text(!last ? 'Siguiente' : widget.canGo ? 'Ir a hacerlo' : 'Entendido'))),
          ])),
        ])))));
  }
}

class _LessonPage extends StatelessWidget {
  final LessonStep step;
  final bool last;
  const _LessonPage({required this.step, required this.last});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme;
    return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // El ejemplo, con Cajita asomada al borde.
      Stack(clipBehavior: Clip.none, children: [
        Container(margin: const EdgeInsets.only(top: 84), padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cs.primaryFixed, borderRadius: BorderRadius.circular(AppRadius.xl)),
          child: Column(children: [
            for (final (i, sample) in step.samples.indexed)
              Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 8), child: _SampleRow(sample)),
          ])),
        Positioned(right: 20, top: 0, child: ClipRect(child: Align(alignment: Alignment.topCenter,
          heightFactor: .78, child: Cajito(width: 100,
            mood: last ? CajitoMood.happy : CajitoMood.pointing)))),
      ]),
      const SizedBox(height: 28),
      Text(step.title, style: displayType(28, color: cs.onSurface, height: 1.12)),
      const SizedBox(height: 10),
      Text(step.text, style: TextStyle(fontSize: 18, height: 1.45, color: cs.onSurfaceVariant)),
    ]));
  }
}

class _SampleRow extends StatelessWidget {
  final Sample sample;
  const _SampleRow(this.sample);

  // Es un dibujo de ejemplo: siempre claro, para que se lea igual de noche.
  static const _ink = Color(0xff06263f), _quiet = Color(0xff4a6374);

  @override
  Widget build(BuildContext context) {
    final on = sample.on;
    final color = on ? Colors.white : sample.off ? _quiet : _ink;
    return Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.md),
        color: on ? _ink : sample.off ? const Color(0xffdcecf6) : Colors.white),
      child: Row(children: [
        Icon(sample.icon, size: 24, color: color),
        const SizedBox(width: 12),
        Expanded(child: Text(sample.label, style: TextStyle(fontSize: 16, height: 1.25, color: color,
          fontWeight: on ? FontWeight.w700 : FontWeight.w400,
          decoration: sample.off ? TextDecoration.lineThrough : null))),
        if (sample.value.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 10),
          child: Text(sample.value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color))),
      ]));
  }
}

/// «?» junto a una opción difícil: abre su lección y vuelve a donde estaba.
class LessonHelp extends StatelessWidget {
  final String id;
  const LessonHelp(this.id, {super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => openLesson(context, lessonById(id), canGo: false),
    icon: const Icon(Icons.help_outline, size: 20), label: const Text('¿Cómo funciona?'));
}
