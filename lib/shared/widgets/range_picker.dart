// Elegir un rango de fechas. Reemplaza al calendario de Flutter, que en
// escritorio ocupa toda la pantalla: aquí es una ventana con atajos y meses.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

import 'adaptive_modal.dart';
import 'app_ui.dart';

/// Devuelve el rango elegido, o null si se cancela. No permite días futuros.
Future<DateTimeRange?> pickRange(BuildContext context, {DateTimeRange? initial}) =>
    adaptiveModal<DateTimeRange>(context, _RangePicker(initial), maxWidth: 840);

const _months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

class _RangePicker extends StatefulWidget {
  final DateTimeRange? initial;
  const _RangePicker(this.initial);
  @override
  State<_RangePicker> createState() => _RangePickerState();
}

class _RangePickerState extends State<_RangePicker> {
  final today = DateUtils.dateOnly(DateTime.now());
  late DateTime? start = widget.initial == null ? null : DateUtils.dateOnly(widget.initial!.start);
  late DateTime? end = widget.initial == null ? null : DateUtils.dateOnly(widget.initial!.end);

  /// Último mes a la vista.
  late DateTime month = DateTime((end ?? today).year, (end ?? today).month);

  DateTime _day(int back) => DateTime(today.year, today.month, today.day - back);
  late final shortcuts = <String, (DateTime, DateTime)>{
    'Hoy': (today, today),
    'Ayer': (_day(1), _day(1)),
    'Últimos 7 días': (_day(6), today),
    'Últimos 30 días': (_day(29), today),
    'Este mes': (DateTime(today.year, today.month), today),
    'Mes pasado': (DateTime(today.year, today.month - 1), DateTime(today.year, today.month, 0)),
    'Este año': (DateTime(today.year), today),
  };

  String get shortcut => shortcuts.entries
      .where((e) => e.value.$1 == start && e.value.$2 == end).firstOrNull?.key ?? '';

  void _use(String name) => setState(() {
    final (from, to) = shortcuts[name]!;
    start = from;
    end = to;
    month = DateTime(to.year, to.month);
  });

  /// Primer toque: inicio. Segundo: fin, aunque se elijan al revés.
  void _tap(DateTime day) => setState(() {
    if (start == null || end != null) {
      start = day;
      end = null;
    } else if (day.isBefore(start!)) {
      end = start;
      start = day;
    } else {
      end = day;
    }
  });

  String _text(DateTime? day) =>
      day == null ? '—' : displayStamp(day.toIso8601String().substring(0, 10));

  Widget _cell(DateTime? day) {
    if (day == null) return const SizedBox(height: 40);
    final cs = Theme.of(context).colorScheme;
    final future = day.isAfter(today);
    final first = day == start, last = day == (end ?? start);
    final edge = first || last;
    final inside = start != null && end != null && !day.isBefore(start!) && !day.isAfter(end!);
    const round = Radius.circular(AppRadius.md);
    return SizedBox(height: 40, child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: inside ? cs.primaryContainer : null,
          borderRadius: BorderRadius.horizontal(
            left: first ? round : Radius.zero, right: last ? round : Radius.zero)),
        child: Material(
          color: edge ? cs.primaryFixed : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(round),
            side: day == today && !edge ? BorderSide(color: cs.primary) : BorderSide.none),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: future ? null : () => _tap(day),
            child: Center(child: Text('${day.day}',
              semanticsLabel: _text(day),
              style: TextStyle(fontSize: 14, fontFamily: 'Inter',
                fontWeight: edge || day == today ? FontWeight.w700 : FontWeight.w400,
                color: edge ? cs.onPrimaryFixed : inside ? cs.onPrimaryContainer
                    : future ? cs.onSurface.withValues(alpha: .32) : cs.onSurface))),
          ),
        ),
      ),
    ));
  }

  Widget _calendar(DateTime shown, {bool back = false, bool next = false}) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w700, color: theme.colorScheme.onSurfaceVariant);
    final offset = shown.weekday - 1;
    final count = DateUtils.getDaysInMonth(shown.year, shown.month);
    // Siempre seis semanas: la ventana no cambia de alto al pasar de mes.
    final days = [for (var i = 0; i < 42; i++)
      i < offset || i >= offset + count ? null : DateTime(shown.year, shown.month, i - offset + 1)];
    final canNext = DateTime(shown.year, shown.month + 1).isBefore(today) ||
        DateTime(shown.year, shown.month + 1) == today;
    void move(int by) => setState(() => month = DateTime(month.year, month.month + by));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        SizedBox(width: 48, child: back ? IconButton(tooltip: 'Mes anterior',
          onPressed: () => move(-1), icon: const Icon(Icons.chevron_left_rounded)) : null),
        Expanded(child: Text('${_months[shown.month - 1]} ${shown.year}',
          textAlign: TextAlign.center, style: theme.textTheme.titleMedium)),
        SizedBox(width: 48, child: next ? IconButton(tooltip: 'Mes siguiente',
          onPressed: canNext ? () => move(1) : null,
          icon: const Icon(Icons.chevron_right_rounded)) : null),
      ]),
      const SizedBox(height: 4),
      Row(children: [for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
        Expanded(child: Text(d, textAlign: TextAlign.center, style: muted))]),
      const SizedBox(height: 4),
      for (var week = 0; week < 6; week++)
        Row(children: [for (final day in days.skip(week * 7).take(7)) Expanded(child: _cell(day))]),
    ]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final wide = box.maxWidth >= 760;
    final chosen = Column(crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min, children: [
        Text(end == null && start != null ? 'Elige el último día' : 'Rango elegido',
          style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        Text(start == null ? 'Toca el primer día'
            : end == null || end == start ? _text(start) : '${_text(start)} – ${_text(end)}',
          style: theme.textTheme.titleMedium),
      ]);
    final buttons = ButtonPair(
      minWidth: 260,
      secondary: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      primary: FilledButton(
        onPressed: start == null ? null
            : () => Navigator.pop(context, DateTimeRange(start: start!, end: end ?? start!)),
        child: const Text('Aplicar')));
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 16, wide ? 24 : 4, wide ? 24 : 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Elegir fechas', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 168, child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final name in shortcuts.keys) Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      backgroundColor: name == shortcut ? cs.primaryContainer : null,
                      foregroundColor: name == shortcut ? cs.onPrimaryContainer : cs.onSurface),
                    onPressed: () => _use(name), child: Text(name))),
              ])),
            const SizedBox(width: 20),
            Expanded(child: _calendar(DateTime(month.year, month.month - 1), back: true)),
            const SizedBox(width: 20),
            Expanded(child: _calendar(month, next: true)),
          ]) else ...[
            FilterBar(options: shortcuts.keys.toList(), selected: shortcut, onSelected: _use),
            const SizedBox(height: 12),
            _calendar(month, back: true, next: true),
          ],
          const Divider(height: 28),
          if (wide) Row(children: [Expanded(child: chosen), SizedBox(width: 300, child: buttons)])
          else ...[chosen, const SizedBox(height: 14), buttons],
        ]),
    );
  });
}
