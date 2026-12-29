// Lecciones de Cajita. Casi todas se practican en la aplicación real (guides.dart).
// Las que piden permisos o cuenta se explican con dibujos: esas llevan [steps].
import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';

/// Fila del ejemplo. [on] la destaca; [off] la muestra apagada.
class Sample {
  final IconData icon;
  final String label, value;
  final bool on, off;
  const Sample(this.icon, this.label, this.value, {this.on = false, this.off = false});
}

class LessonStep {
  final String title, text;
  final List<Sample> samples;
  const LessonStep(this.title, this.text, this.samples);
}

class Lesson {
  final String id, title, detail;
  final IconData icon;

  /// Sección que se abre al terminar.
  final int page;
  final List<LessonStep> steps;
  const Lesson(this.id, this.title, this.detail, this.icon, this.page, [this.steps = const []]);
}

Lesson lessonById(String id) => lessons.firstWhere((l) => l.id == id);

const lessons = [
  Lesson('vender', 'Vender y cobrar', 'Del producto al vuelto', Icons.point_of_sale_outlined, 1),
  Lesson('productos', 'Agregar productos', 'Precio, costo y stock', Icons.inventory_2_outlined, 3),
  Lesson('lotes', 'Lotes y vencimientos', 'Para lo que se malogra', Icons.event_available_outlined, 13),
  Lesson('variantes', 'Variantes', 'Tamaños, tallas y colores', Icons.layers_outlined, 3),
  Lesson('kardex', 'Kardex', 'La historia de cada producto', Icons.swap_vert, 6),
  Lesson('caja', 'Caja del día', 'Abrir, vender y cuadrar', Icons.wallet_outlined, 8),
  Lesson('fiado', 'Ventas al fiado', 'Quién te debe y cuánto', Icons.account_balance_wallet_outlined, 16),
  Lesson('cotizar', 'Cotizaciones', 'Pasa un precio sin vender', Icons.request_quote_outlined, 15),
  Lesson('yape', 'Yape y Plin', 'Mira si el pago llegó', Icons.qr_code_2, 24, [
    LessonStep('$appName ve el aviso', 'Cuando llega un pago al celular, te muestra quién y cuánto.', [
      Sample(Icons.notifications_active_outlined, 'Ana te pagó', 'S/ 25.00', on: true),
    ]),
    LessonStep('Compruébalo al cobrar', 'Así no dependes de una captura de pantalla.', [
      Sample(Icons.receipt_long_outlined, 'La venta', 'S/ 25.00'),
      Sample(Icons.check_circle_outline, 'Pago de Ana', 'Llegó', on: true),
    ]),
    LessonStep('Actívalo una vez', 'En Ajustes, Métodos de pago: Leer avisos de Yape y Plin.', [
      Sample(Icons.toggle_on_outlined, 'Leer avisos de Yape y Plin', '', on: true),
    ]),
  ]),
  Lesson('copia', 'Cuidar tus datos', 'Por si pierdes el celular', Icons.cloud_done_outlined, 13, [
    LessonStep('Con tu cuenta', 'Enciende la copia automática. Se guarda sola.', [
      Sample(Icons.cloud_upload_outlined, 'Copia automática', 'Encendida', on: true),
    ]),
    LessonStep('Sin cuenta', 'Exporta una copia y guárdala fuera del celular.', [
      Sample(Icons.file_download_outlined, 'Copia de seguridad', 'Ajustes', on: true),
    ]),
    LessonStep('Para recuperarla', 'Entra con el mismo correo en tu celular nuevo.', [
      Sample(Icons.smartphone_outlined, 'Celular nuevo', ''),
      Sample(Icons.check_circle_outline, 'Tu negocio', 'De vuelta', on: true),
    ]),
  ]),
];
