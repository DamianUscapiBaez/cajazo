// Qué se puede teclear en un campo numérico. Los topes los revisa cada formulario.
import 'package:flutter/services.dart';

/// Solo dígitos y una coma o punto. Lo que no encaja no llega a escribirse.
class DecimalInput extends TextInputFormatter {
  final RegExp _allowed;
  DecimalInput({int decimals = 2, int digits = 9})
      : _allowed = RegExp('^\\d{0,$digits}([.,]\\d{0,$decimals})?\$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      // Borrar siempre se permite, para poder arreglar un valor antiguo.
      newValue.text.length < oldValue.text.length || _allowed.hasMatch(newValue.text)
          ? newValue : oldValue;
}

/// Importes: hasta 2 decimales. Cantidades y pesos: hasta 3.
final moneyInput = [DecimalInput()], quantityInput = [DecimalInput(decimals: 3)];
