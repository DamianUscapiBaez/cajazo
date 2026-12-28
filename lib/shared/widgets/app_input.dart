// GUÍA DE MANTENIMIENTO: Campo común con etiqueta externa. cleanInputDecoration define fondo, borde y espaciado; AppInput recibe value y onChanged.
// Campo reutilizable: cambia aquí el aspecto común, no la lógica de cada pantalla.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pos_pro/shared/number_input.dart';

InputDecoration cleanInputDecoration(
  BuildContext context, {
  String? hint,
  Widget? suffix,
}) {
  final theme = Theme.of(context).inputDecorationTheme;
  return InputDecoration(
    hintText: hint,
    suffixIcon: suffix,
    filled: theme.filled,
    fillColor: theme.fillColor,
    contentPadding: theme.contentPadding,
    border: theme.border,
    enabledBorder: theme.enabledBorder,
    focusedBorder: theme.focusedBorder,
    errorBorder: theme.errorBorder,
    focusedErrorBorder: theme.focusedErrorBorder,
  );
}

class FieldLabel extends StatelessWidget {
  final String label;
  const FieldLabel(this.label, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontWeight: FontWeight.w400),
    ),
  );
}

class AppInput extends StatelessWidget {
  final String label, value;
  final String? hint;
  final ValueChanged<String> onChanged;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;
  final bool readOnly;
  final int maxLines;
  const AppInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.validator,
    this.keyboardType,
    this.inputFormatters,
    this.suffix,
    this.readOnly = false,
    this.maxLines = 1,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label),
      TextFormField(
        initialValue: value,
        readOnly: readOnly,
        maxLines: maxLines,
        keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
        // Un teclado numérico también deja pegar letras o repetir el punto.
        inputFormatters: inputFormatters ?? (keyboardType == TextInputType.number
            ? [FilteringTextInputFormatter.digitsOnly]
            : keyboardType == const TextInputType.numberWithOptions(decimal: true) ? quantityInput : null),
        textInputAction: maxLines > 1 ? TextInputAction.newline : null,
        decoration: cleanInputDecoration(context, hint: hint, suffix: suffix),
        onChanged: onChanged,
        validator: validator,
      ),
    ],
  );
}
