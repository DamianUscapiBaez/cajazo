// Piezas visuales comunes. Toda pantalla nueva debe construirse con estas.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';

import 'cajazo_identity.dart';

/// '2026-01-31 18:05' → '31/01/2026 18:05'. Un valor desconocido se muestra igual.
String displayStamp(Object? value) {
  final raw = '${value ?? ''}'.trim();
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}:\d{2}))?').firstMatch(raw);
  if (m == null) return raw.isEmpty ? '—' : raw;
  final time = m[4];
  return '${m[3]}/${m[2]}/${m[1]}${time == null ? '' : ' $time'}';
}

/// plural(1, 'producto') → '1 producto'; plural(3, 'producto') → '3 productos'.
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

enum StatusTone { neutral, info, success, warning, danger }

/// Color de un estado en modo claro u oscuro.
Color toneColor(BuildContext context, StatusTone tone) {
  final cs = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (tone) {
    StatusTone.neutral => cs.onSurfaceVariant,
    StatusTone.info => cs.primary,
    StatusTone.success => dark ? statusSuccess.$2 : statusSuccess.$1,
    StatusTone.warning => dark ? statusWarning.$2 : statusWarning.$1,
    StatusTone.danger => cs.error,
  };
}

/// Etiqueta compacta de estado: Pendiente, Pagado, Anulada…
class StatusPill extends StatelessWidget {
  final String label;
  final StatusTone tone;
  const StatusPill(this.label, {super.key, this.tone = StatusTone.neutral});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = toneColor(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? .18 : .10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Indicador numérico. Con [onTap] actúa como acceso al módulo relacionado.
class StatCard extends StatelessWidget {
  final String label, value;
  final String? detail;
  final IconData icon;
  final IconTone tone;
  final VoidCallback? onTap;
  const StatCard({super.key, required this.label, required this.value,
    required this.icon, this.detail, this.tone = IconTone.primary, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(label, maxLines: 2,
                  overflow: TextOverflow.ellipsis, style: muted?.copyWith(fontSize: 13))),
                const SizedBox(width: AppSpace.sm),
                ToneIcon(icon, size: 32, tone: tone, solid: true),
              ]),
              const SizedBox(height: AppSpace.md),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: theme.textTheme.headlineSmall),
              ),
              const SizedBox(height: 2),
              Text(detail ?? '', maxLines: 1,
                overflow: TextOverflow.ellipsis, style: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista de filas dentro de una sola tarjeta, separadas por una línea.
class ListCard extends StatelessWidget {
  final List<Widget> children;
  const ListCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          children[i],
        ],
      ],
    ),
  );
}

/// Filtro de una sola opción: un riel con la elegida rellena. Puede mostrar
/// cuántos registros hay en cada una. Si no entran todas aparecen flechas.
class FilterBar extends StatefulWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String>? onSelected;

  /// Texto visible cuando difiere del valor guardado.
  final String Function(String)? labelOf;
  final Map<String, int>? counts;
  final Map<String, StatusTone> tones;
  final Map<String, IconData> icons;
  const FilterBar({super.key, required this.options, required this.selected,
    required this.onSelected, this.labelOf, this.counts,
    this.tones = const {}, this.icons = const {}});

  @override
  State<FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends State<FilterBar> {
  static const _time = Duration(milliseconds: 180);
  final scroll = ScrollController();
  bool before = false, after = false;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  bool _measure(ScrollMetrics m) {
    final left = m.extentBefore > 4, right = m.extentAfter > 4;
    if (mounted && (left != before || right != after)) {
      setState(() { before = left; after = right; });
    }
    return false;
  }

  void _move(int direction) {
    if (!scroll.hasClients) return;
    final p = scroll.position;
    p.animateTo((p.pixels + direction * p.viewportDimension * .7)
      .clamp(p.minScrollExtent, p.maxScrollExtent).toDouble(),
      duration: _time, curve: Curves.easeOut);
  }

  void _pick(BuildContext item, String option) {
    final box = item.findRenderObject();
    if (box != null && scroll.hasClients) {
      scroll.position.ensureVisible(box, alignment: .5, duration: _time, curve: Curves.easeOut);
    }
    widget.onSelected?.call(option);
  }

  Widget _item(String option) {
    final cs = Theme.of(context).colorScheme;
    final on = option == widget.selected;
    final ink = on ? cs.onPrimaryFixed : cs.onSurfaceVariant;
    final tone = widget.tones[option];
    final icon = widget.icons[option];
    final count = widget.counts?[option];
    TextStyle type(double size, Color color) => TextStyle(fontFamily: 'Inter',
      fontSize: size, fontWeight: FontWeight.w700, color: color,
      fontFeatures: const [FontFeature.tabularFigures()]);
    return Builder(builder: (item) => Semantics(
      button: true, selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: widget.onSelected == null ? null : () => _pick(item, option),
        child: AnimatedContainer(
          duration: _time, curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? cs.primaryFixed : cs.primaryFixed.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 17, color: ink), const SizedBox(width: 6)],
            if (tone != null) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle,
                color: on ? cs.onPrimaryFixed : toneColor(context, tone))),
              const SizedBox(width: 8),
            ],
            Text(widget.labelOf?.call(option) ?? option, style: type(14, ink)),
            if (count != null) Container(
              margin: const EdgeInsets.only(left: 8),
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: on ? cs.onPrimaryFixed.withValues(alpha: .16) : cs.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Text('$count', textAlign: TextAlign.center, style: type(12, ink))),
          ]),
        ),
      ),
    ));
  }

  Widget _arrow(bool left) {
    final cs = Theme.of(context).colorScheme;
    return Positioned(
      top: 0, bottom: 0, left: left ? 0 : null, right: left ? null : 0,
      child: Semantics(button: true, label: left ? 'Filtros anteriores' : 'Más filtros',
        child: InkWell(
          onTap: () => _move(left ? -1 : 1),
          child: Container(
            width: 48,
            alignment: left ? Alignment.centerLeft : Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: [cs.surface, cs.surface, cs.surface.withValues(alpha: 0)],
              stops: const [0, .55, 1])),
            child: Icon(left ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              size: 22, color: cs.primary),
          ),
        )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Align(alignment: Alignment.centerLeft, child: Material(
      color: cs.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: cs.outlineVariant)),
      child: Stack(children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _measure(n.metrics),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) => _measure(n.metrics),
            child: SingleChildScrollView(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final option in widget.options) _item(option),
              ]),
            ),
          ),
        ),
        if (before) _arrow(true),
        if (after) _arrow(false),
      ]),
    ));
  }
}

/// Filtro desplegable, para listas largas (categorías) u orden. Se pinta con
/// el color de marca cuando está filtrando algo.
class FilterMenu extends StatelessWidget {
  final IconData icon;
  final String label, value;

  /// Valor que no filtra nada, por ejemplo «Todas».
  final String neutral;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final String Function(String)? labelOf;
  final Map<String, int>? counts;
  const FilterMenu({super.key, required this.icon, required this.label,
    required this.value, required this.neutral, required this.options,
    required this.onSelected, this.labelOf, this.counts});

  String _name(String option) => labelOf?.call(option) ?? option;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final active = value != neutral;
    final ink = active ? cs.onPrimaryContainer : cs.onSurface;
    return PopupMenuButton<String>(
      tooltip: label,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 320, maxHeight: 420),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final option in options) PopupMenuItem(value: option, child: Row(children: [
          SizedBox(width: 28, child: option == value
              ? Icon(Icons.check_rounded, size: 20, color: cs.primary) : null),
          Expanded(child: Text(_name(option), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: option == value ? FontWeight.w700 : FontWeight.w400))),
          if (counts != null) Padding(padding: const EdgeInsets.only(left: 12),
            child: Text('${counts![option] ?? 0}', style: theme.textTheme.bodySmall
              ?.copyWith(color: cs.onSurfaceVariant))),
        ])),
      ],
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? cs.primaryContainer : cs.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: active ? cs.primary : cs.outlineVariant)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: active ? ink : cs.primary),
          const SizedBox(width: 8),
          Text('$label ', style: theme.textTheme.bodyMedium?.copyWith(
            color: active ? ink : cs.onSurfaceVariant)),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170),
            child: Text(_name(value), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(color: ink))),
          Icon(Icons.expand_more_rounded, size: 20, color: ink),
        ]),
      ),
    );
  }
}

/// Aviso breve dentro de una pantalla.
class InfoNote extends StatelessWidget {
  final String text;
  final IconData icon;
  const InfoNote(this.text, {super.key, this.icon = Icons.info_outline});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: cs.onSurfaceVariant),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: cs.onSurfaceVariant))),
      ]),
    );
  }
}

/// Dos botones de decisión (Cancelar / Guardar). Van lado a lado si caben con
/// el texto completo; en pantallas angostas se apilan, con el principal arriba.
class ButtonPair extends StatelessWidget {
  final Widget primary, secondary;

  /// Ancho mínimo para ir lado a lado; bájalo si ambos textos son cortos.
  final double minWidth;
  const ButtonPair({super.key, required this.primary, required this.secondary,
    this.minWidth = 340});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final needed = minWidth * MediaQuery.textScalerOf(context).scale(1);
    if (box.maxWidth < needed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [primary, const SizedBox(height: AppSpace.sm), secondary],
      );
    }
    return Row(children: [
      Expanded(child: secondary),
      const SizedBox(width: AppSpace.md),
      Expanded(child: primary),
    ]);
  });
}

/// Botón compacto con el icono sobre el texto. El texto se reduce, no se corta.
class StackedButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  const StackedButton({super.key, required this.icon, required this.label,
    required this.onPressed, this.danger = false});

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 52),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      foregroundColor: danger ? Theme.of(context).colorScheme.error : null,
    ),
    onPressed: onPressed,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 20),
      const SizedBox(height: 4),
      FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
    ]),
  );
}

/// Reparte botones en filas iguales. Si no caben todos en una fila usa dos
/// columnas; cuando sobra uno, ocupa la fila completa.
class ButtonGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  const ButtonGrid({super.key, required this.children, this.minWidth = 72});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    const gap = AppSpace.sm;
    final count = children.length;
    final min = minWidth * MediaQuery.textScalerOf(context).scale(1);
    final oneRow = count * min + (count - 1) * gap <= box.maxWidth;
    final columns = oneRow || count < 2 ? count : 2;
    final width = (box.maxWidth - (columns - 1) * gap) / columns;
    return Wrap(spacing: gap, runSpacing: gap, children: [
      for (var i = 0; i < count; i++)
        SizedBox(
          width: columns == 2 && count.isOdd && i == count - 1 ? box.maxWidth : width,
          child: children[i],
        ),
    ]);
  });
}

/// Barra de trabajo de una pantalla. En escritorio va en una sola línea:
/// buscador, filtros y botones a la derecha. En celular se apila.
class PageTools extends StatelessWidget {
  final Widget? search, filters;
  final String? note;
  final List<Widget> actions;
  const PageTools({super.key, this.search, this.filters, this.note, this.actions = const []});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final theme = Theme.of(context);
    final info = note == null ? null : Text(note!, style: theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant));
    final end = <Widget>[?info, ...actions];
    if (!AppLayout.fits(box.maxWidth, RecordTable.minWidth)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ?search,
        if (search != null && filters != null) const SizedBox(height: AppSpace.md),
        ?filters,
        if (end.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center, children: end),
        ],
      ]);
    }
    return Row(children: [
      // Sin filtros, el buscador cede espacio para que los botones entren.
      if (search != null && filters == null)
        Expanded(child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420), child: search)))
      else ...[
        if (search != null) ...[
          SizedBox(width: box.maxWidth >= 1300 ? 420 : 260, child: search),
          const SizedBox(width: AppSpace.md),
        ],
        Expanded(child: filters ?? const SizedBox.shrink()),
      ],
      for (final item in end) Padding(
        padding: const EdgeInsets.only(left: AppSpace.sm), child: item),
    ]);
  });
}

/// Columna de [RecordTable]. Con [width] es fija; si no, reparte lo que sobra.
class RecordColumn {
  final String label;
  final double? width;
  final int flex;
  final bool end;
  const RecordColumn(this.label, {this.width, this.flex = 2, this.end = false});
}

/// Fila de [RecordTable]. Las celdas se construyen solo si se van a mostrar.
class RecordRow {
  final List<Widget> Function() cells;
  final Widget Function() compact;
  final Widget Function()? expanded;

  /// Filas hijas (variantes): van con su fila y no cuentan para el paginado.
  final List<RecordRow> Function()? children;
  final VoidCallback? onTap;
  const RecordRow({required this.cells, required this.compact, this.expanded,
    this.children, this.onTap});
}

/// Lista de registros. En escritorio es una tabla con páginas; en celular,
/// fichas con «Ver más». Solo construye las filas que se están viendo.
class RecordTable extends StatefulWidget {
  static const double minWidth = 820;
  static const pageSizes = [10, 25, 50];
  final List<RecordColumn> columns;
  final int count;
  final RecordRow Function(int index) row;

  /// Búsqueda y filtros aplicados: al cambiar se vuelve a la primera página.
  final Object? resetKey;

  /// Cómo se agrupan las filas en celular; por defecto, una sola tarjeta.
  final Widget Function(List<Widget>)? compactLayout;
  const RecordTable({super.key, required this.columns, required this.count,
    required this.row, this.resetKey, this.compactLayout});

  @override
  State<RecordTable> createState() => _RecordTableState();
}

class _RecordTableState extends State<RecordTable> {
  /// La cantidad de filas elegida vale para todas las tablas de la sesión.
  static int lastSize = RecordTable.pageSizes.first;
  int size = lastSize, page = 0, shown = 24;

  @override
  void didUpdateWidget(RecordTable old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) { page = 0; shown = 24; }
  }

  void _open(int next) {
    setState(() => page = next);
    // Si el inicio de la tabla quedó arriba, la página nueva empieza a la vista.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is RenderBox && box.localToGlobal(Offset.zero).dy < 60) {
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200));
      }
    });
  }

  Widget _line(List<Widget> cells) => Row(children: [
    for (final (i, column) in widget.columns.indexed) ...[
      if (i > 0) const SizedBox(width: 20),
      if (column.width != null)
        SizedBox(width: column.width, child: _cell(column, cells[i]))
      else
        Expanded(flex: column.flex, child: _cell(column, cells[i])),
    ],
  ]);

  Widget _cell(RecordColumn column, Widget child) => Align(
    alignment: column.end ? Alignment.centerRight : Alignment.centerLeft, child: child);

  List<Widget> _row(RecordRow row) => [
    const Divider(height: 1),
    InkWell(onTap: row.onTap, child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: _line(row.cells())),
    )),
    if (row.expanded case final build?) build(),
    if (row.children case final children?)
      for (final child in children()) ..._row(child),
  ];

  /// Primera, última y vecinas de la actual; null marca un salto.
  List<int?> _numbers(int current, int pages) {
    if (pages <= 7) return [for (var i = 0; i < pages; i++) i];
    final near = {0, pages - 1, for (var i = current - 1; i <= current + 1; i++)
      if (i > 0 && i < pages - 1) i}.toList()..sort();
    return [for (final (i, n) in near.indexed) ...[
      if (i > 0 && n - near[i - 1] > 1) null, n,
    ]];
  }

  Widget _footer(int current, int pages, int from, int to) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    Widget number(int? n) => n == null
        ? SizedBox(width: 24, child: Text('…', textAlign: TextAlign.center, style: muted))
        : Semantics(button: true, selected: n == current, label: 'Página ${n + 1}',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: n == current ? null : () => _open(n),
              child: Container(
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: n == current ? cs.primaryFixed : null,
                  borderRadius: BorderRadius.circular(AppRadius.sm)),
                child: Text('${n + 1}', style: theme.textTheme.titleSmall?.copyWith(
                  color: n == current ? cs.onPrimaryFixed : cs.onSurface)))));
    return ColoredBox(color: cs.surfaceContainerLow, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Text('${from + 1}–$to de ${widget.count}', style: muted),
        const SizedBox(width: 20),
        PopupMenuButton<int>(
          tooltip: 'Filas por página',
          onSelected: (value) => setState(() {
            // Se conserva a la vista el primer registro de la página actual.
            page = from ~/ value;
            size = lastSize = value;
          }),
          itemBuilder: (_) => [
            for (final value in RecordTable.pageSizes)
              PopupMenuItem(value: value, child: Text('$value filas')),
          ],
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(
            mainAxisSize: MainAxisSize.min, children: [
              Text('$size filas por página', style: muted),
              Icon(Icons.expand_more_rounded, size: 18, color: cs.onSurfaceVariant),
            ])),
        ),
        const Spacer(),
        IconButton(tooltip: 'Página anterior',
          onPressed: current == 0 ? null : () => _open(current - 1),
          icon: const Icon(Icons.chevron_left_rounded)),
        for (final n in _numbers(current, pages)) Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: SizedBox(height: 36, child: Center(widthFactor: 1, child: number(n)))),
        IconButton(tooltip: 'Página siguiente',
          onPressed: current == pages - 1 ? null : () => _open(current + 1),
          icon: const Icon(Icons.chevron_right_rounded)),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final count = widget.count;
    if (!AppLayout.fits(box.maxWidth, RecordTable.minWidth)) {
      final visible = shown < count ? shown : count;
      final items = [for (var i = 0; i < visible; i++) widget.row(i).compact()];
      final list = widget.compactLayout?.call(items) ?? ListCard(children: items);
      if (visible == count) return list;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        list,
        const SizedBox(height: AppSpace.md),
        Center(child: OutlinedButton.icon(
          onPressed: () => setState(() => shown += 24),
          icon: const Icon(Icons.expand_more_rounded),
          label: Text('Ver más · ${count - visible} restantes'))),
      ]);
    }
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pages = count == 0 ? 1 : (count / size).ceil();
    final current = page < pages ? page : pages - 1;
    final from = current * size;
    final to = from + size < count ? from + size : count;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ColoredBox(color: cs.surfaceContainerLow, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: _line([for (final column in widget.columns) Text(column.label, maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700, color: cs.onSurfaceVariant))]),
        )),
        for (var i = from; i < to; i++) ..._row(widget.row(i)),
        if (count > RecordTable.pageSizes.first) ...[
          const Divider(height: 1),
          _footer(current, pages, from, to),
        ],
      ]),
    );
  });
}

/// Elige entre la distribución de escritorio y la de celular según el espacio
/// real de la pantalla, no según el dispositivo.
class WideOr extends StatelessWidget {
  final Widget Function() wide, narrow;
  const WideOr({super.key, required this.wide, required this.narrow});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) =>
      AppLayout.fits(box.maxWidth, RecordTable.minWidth) ? wide() : narrow());
}

/// Texto de una celda: una línea, y nunca empuja a las demás columnas.
class CellText extends StatelessWidget {
  final String text;
  final bool strong, muted;
  const CellText(this.text, {super.key, this.strong = false, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: (strong ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)
          ?.copyWith(color: muted ? theme.colorScheme.onSurfaceVariant : null));
  }
}

/// Qué parte del total representa un valor, con su barra.
class ShareBar extends StatelessWidget {
  final num value, total;
  const ShareBar(this.value, this.total, {super.key});

  @override
  Widget build(BuildContext context) {
    final part = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0).toDouble();
    return Row(children: [
      Expanded(child: LinearProgressIndicator(value: part, minHeight: 6,
        borderRadius: BorderRadius.circular(AppRadius.sm))),
      const SizedBox(width: 10),
      SizedBox(width: 44, child: CellText('${(part * 100).round()} %', muted: true)),
    ]);
  }
}

/// Reparte bloques en columnas parejas conservando su orden. Cada bloque
/// indica cuánto ocupa; en celular quedan uno debajo de otro.
class BlockColumns extends StatelessWidget {
  final List<(int, Widget)> blocks;
  final double min;
  final int max;

  /// Separación vertical entre bloques de una misma columna.
  final double spacing;
  const BlockColumns({super.key, required this.blocks, this.min = 400, this.max = 3,
    this.spacing = AppSpace.md});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    const gap = AppSpace.lg;
    final count = ((box.maxWidth + gap) / (min + gap)).floor().clamp(1, max);
    final total = blocks.fold<int>(0, (sum, b) => sum + b.$1);
    final columns = List.generate(count, (_) => <Widget>[]);
    var before = 0;
    for (final (weight, child) in blocks) {
      final middle = before + weight / 2;
      columns[(middle * count / total).floor().clamp(0, count - 1)].add(child);
      before += weight;
    }
    Widget column(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final item in items) Padding(
          padding: EdgeInsets.only(bottom: spacing), child: item),
      ]);
    if (count == 1) return column(columns.first);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, items) in columns.indexed) ...[
        if (i > 0) const SizedBox(width: gap),
        Expanded(child: column(items)),
      ],
    ]);
  });
}
