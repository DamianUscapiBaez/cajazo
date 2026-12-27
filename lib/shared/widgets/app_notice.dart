// Único aviso breve de la app (parte inferior de la pantalla).
// Úsalo al crear, editar o eliminar un registro y cuando algo falla; no para
// interruptores ni preferencias, cuyo cambio ya se ve en pantalla.
import 'package:flutter/material.dart';

enum NoticeTone { info, success, error }

/// Deduce el tono por el texto para que el mismo mensaje se vea igual siempre.
NoticeTone noticeTone(String text) {
  if (text.startsWith('No se ') || text.startsWith('Sin guardar')) return NoticeTone.error;
  final done = RegExp(r'^Se \w+ó |\b(guardad|registrad|actualizad|eliminad|cread|importad|publicad|copiad|retirad)[oa]s?\b',
    caseSensitive: false);
  return done.hasMatch(text) ? NoticeTone.success : NoticeTone.info;
}

void showNotice(BuildContext context, String text, {NoticeTone? tone, SnackBarAction? action}) {
  final kind = tone ?? noticeTone(text);
  final (icon, color) = switch (kind) {
    NoticeTone.success => (Icons.check_circle_rounded, const Color(0xff7fd6ab)),
    NoticeTone.error => (Icons.error_rounded, const Color(0xffffb4ab)),
    NoticeTone.info => (Icons.info_rounded, const Color(0xffb9c6ff)),
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      // Solo flotando admite un ancho propio.
      behavior: SnackBarBehavior.floating,
      // En tablet, web y escritorio no se estira de lado a lado.
      width: MediaQuery.sizeOf(context).width >= 640 ? 460 : null,
      duration: Duration(seconds: kind == NoticeTone.error || action != null ? 5 : 3),
      action: action,
      persist: false, // Con botón, Flutter lo dejaría fijo tapando la pantalla.
      content: Row(children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ]),
    ));
}
