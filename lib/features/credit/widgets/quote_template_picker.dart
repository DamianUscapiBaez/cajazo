import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/documents/quotes/quote_template.dart';

/// Miniaturas esquemáticas distintas; la previsualización completa utiliza el PDF real.
class QuoteTemplatePicker extends StatelessWidget {
  final QuoteTemplate selected;
  final ValueChanged<QuoteTemplate>? onChanged;
  final Color accent;
  final Widget Function(QuoteTemplate)? previewBuilder;
  final String Function(QuoteTemplate)? titleBuilder, descriptionBuilder;
  const QuoteTemplatePicker({super.key, required this.selected, this.onChanged,
    required this.accent, this.previewBuilder, this.titleBuilder,
    this.descriptionBuilder});

  /// Trazo de una miniatura; también lo usan las plantillas del catálogo.
  static Widget line(double width, {double height = 3, Color? color}) => Align(
    alignment: Alignment.centerLeft, child: Container(width: width, height: height,
      decoration: BoxDecoration(color: color ?? paperInk.withValues(alpha: .16), borderRadius: BorderRadius.circular(2))));

  /// Hoja de papel en la que se dibuja cada miniatura.
  static Widget frame(Widget child) => Container(height: 106, width: 84,
    padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: paper, border: Border.all(color: colorSwatchOutline), borderRadius: BorderRadius.circular(5)),
    child: child);

  Widget thumbnail(QuoteTemplate t) => frame(switch (t) {
      QuoteTemplate.executive => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 15, color: accent), const SizedBox(height: 7),
        line(40), const SizedBox(height: 5), line(53),
        const SizedBox(height: 9), line(65, color: accent),
        for (var i = 0; i < 3; i++) ...[const SizedBox(height: 5), line(65)],
        const Spacer(), Align(alignment: Alignment.centerRight, child: Container(width: 33, height: 9, color: accent)),
      ]),
      QuoteTemplate.compact => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        line(32, height: 6, color: accent), const SizedBox(height: 4), line(56),
        const SizedBox(height: 5), line(64, color: accent),
        for (var i = 0; i < 4; i++) ...[const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [line(36), line(13)])],
        const Spacer(), line(64, height: 1, color: accent),
        const SizedBox(height: 4), Align(alignment: Alignment.centerRight, child: line(26, height: 5, color: accent)),
      ]),
      QuoteTemplate.editorial => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Container(width: 6, height: 22, color: accent), const SizedBox(width: 5),
          Column(children: [line(42, height: 6, color: accent), const SizedBox(height: 5), line(36)])]),
        const SizedBox(height: 8), line(45), const SizedBox(height: 6),
        for (var i = 0; i < 2; i++) ...[line(67, height: 9), const SizedBox(height: 5)],
        const Spacer(), Container(height: 15, color: accent),
      ]),
    });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (_, bounds) {
      final wide = bounds.maxWidth >= 780;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final template in QuoteTemplate.values)
          SizedBox(width: wide ? (bounds.maxWidth - 20) / 3 : bounds.maxWidth,
            child: Card(child: InkWell(onTap: onChanged == null ? null : () => onChanged!(template),
              child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
                previewBuilder?.call(template) ?? thumbnail(template),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Icon(selected == template ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: selected == template ? cs.primary : cs.outline, size: 19),
                  const SizedBox(height: 5), Text(titleBuilder?.call(template) ?? template.title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4), Text(descriptionBuilder?.call(template) ?? template.description, style: Theme.of(context).textTheme.bodySmall),
                ])),
              ])))),
          ),
      ]);
    });
  }
}
