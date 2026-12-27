// Campo con ícono en su propio cuadro. Resalta el que se está escribiendo.
import 'package:flutter/material.dart';

class IconField extends StatefulWidget {
  final String label, hint;
  final IconData icon;
  final TextEditingController controller;
  final bool optional, large;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final String? Function(String?)? validator;
  const IconField({super.key, required this.label, required this.hint,
    required this.icon, required this.controller, this.optional = false,
    this.large = false, this.keyboardType,
    this.capitalization = TextCapitalization.none, this.validator});
  @override
  State<IconField> createState() => _IconFieldState();
}

class _IconFieldState extends State<IconField> {
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(update);
    widget.controller.addListener(update);
  }

  void update() { if (mounted) setState(() {}); }

  @override
  void dispose() {
    widget.controller.removeListener(update);
    focus.dispose();
    super.dispose();
  }

  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color, width: width));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final active = focus.hasFocus;
    final strong = active || widget.controller.text.isNotEmpty;
    final size = widget.large ? 19.0 : 16.5;
    final gap = widget.large ? 13.0 : 9.0;
    final label = theme.textTheme.bodyMedium?.copyWith(fontSize: widget.large ? 16 : 14);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeSemantics(child: Row(children: [
        Expanded(child: Text(widget.label, style: label?.copyWith(
          fontWeight: FontWeight.w700, color: cs.onSurface))),
        if (widget.optional)
          Text('Opcional', style: label?.copyWith(color: cs.onSurfaceVariant)),
      ])),
      const SizedBox(height: 8),
      Semantics(label: widget.optional ? '${widget.label}, opcional' : widget.label,
        child: TextFormField(
          controller: widget.controller, focusNode: focus,
          keyboardType: widget.keyboardType,
          textCapitalization: widget.capitalization,
          textInputAction: TextInputAction.next,
          style: TextStyle(fontSize: size, height: 1.3, color: cs.onSurface,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w400),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(fontSize: size, height: 1.3,
              fontWeight: FontWeight.w400, color: cs.onSurfaceVariant),
            filled: true, fillColor: cs.surface,
            contentPadding: EdgeInsets.symmetric(vertical: widget.large ? 21 : 19),
            prefixIcon: Padding(padding: EdgeInsets.fromLTRB(gap, gap, 14, gap),
              child: AnimatedContainer(
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 120),
                width: 42, height: 42,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(11),
                  color: active ? cs.primaryFixed : cs.primaryFixed.withValues(alpha: .18)),
                child: Icon(widget.icon, size: 22,
                  color: active ? cs.onPrimaryFixed : cs.primary))),
            prefixIconConstraints: const BoxConstraints(),
            enabledBorder: border(cs.outlineVariant, 1.5),
            focusedBorder: border(cs.primary, 2.5),
            errorBorder: border(cs.error, 1.5),
            focusedErrorBorder: border(cs.error, 2.5)),
          validator: widget.validator)),
    ]);
  }
}
