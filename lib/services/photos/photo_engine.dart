// Edición y compresión local, sin modelos ni servicios externos.
import 'dart:convert';

import 'package:image/image.dart' as img;

typedef PhotoSpec = Map<String, dynamic>;

/// Conserva la proporción y limita el JPEG a 48 KiB antes de Base64.
String renderPhoto(PhotoSpec job) {
  final raw = job['source'] as String;
  if (raw.length > 5500000)
    throw const FormatException('Foto demasiado grande.');
  img.Decoder.defaultMaxPixels = 4 * 1024 * 1024;
  final decoded = img.decodeImage(base64Decode(raw), frame: 0);
  if (decoded == null) throw const FormatException('No se pudo leer la foto.');
  var photo = preparePhoto(decoded, job);
  final size = (job['size'] as int? ?? 800).clamp(256, 640).toInt();
  if (photo.width > size || photo.height > size) {
    photo = img.copyResize(
      photo,
      width: photo.width >= photo.height ? size : null,
      height: photo.height > photo.width ? size : null,
      interpolation: img.Interpolation.average,
    );
  }
  if (job['enhance'] == true)
    img.adjustColor(photo, brightness: 1.05, contrast: 1.07);
  final light = (job['light'] as num? ?? 0).toDouble();
  if (light > 0) lightenPhoto(photo, light);
  // JPEG no admite transparencia: componer sobre blanco sin recortar el objeto.
  final rgb = img.Image(width: photo.width, height: photo.height);
  img.fill(rgb, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(rgb, photo);
  photo = rgb;
  while (true) {
    for (final quality in [76, 65, 54, 42, 32]) {
      final bytes = img.encodeJpg(photo, quality: quality);
      if (bytes.length <= 48 * 1024) return base64Encode(bytes);
    }
    if (photo.width <= 160 && photo.height <= 160)
      throw const FormatException('No se pudo comprimir la foto.');
    photo = img.copyResize(
      photo,
      width: photo.width >= photo.height ? (photo.width * .8).round() : null,
      height: photo.height > photo.width ? (photo.height * .8).round() : null,
      interpolation: img.Interpolation.average,
    );
  }
}

/// Ganancia y desplazamiento de "Aclarar". La vista previa usa los mismos.
(double, double) lightCurve(double amount) {
  final t = amount.clamp(0, 1).toDouble();
  return (1 + .45 * t, 18 * t);
}

void lightenPhoto(img.Image photo, double amount) {
  final (gain, lift) = lightCurve(amount);
  num tone(num v) => (v * gain + lift).clamp(0, 255);
  for (final p in photo) {
    p..r = tone(p.r)..g = tone(p.g)..b = tone(p.b);
  }
}

/// Cuánto aclarar según lo oscura que esté: nada si ya tiene buena luz.
double suggestedLight(img.Image photo) {
  var sum = 0.0, count = 0;
  for (var y = 0; y < photo.height; y += 8) {
    for (var x = 0; x < photo.width; x += 8) {
      sum += photo.getPixel(x, y).luminance;
      count++;
    }
  }
  final mean = count == 0 ? 128 : sum / count;
  return ((165 - mean) / 110).clamp(.15, 1).toDouble();
}

img.Image preparePhoto(img.Image source, PhotoSpec spec) {
  var im = img.bakeOrientation(source);
  final angle = (spec['rotation'] as int? ?? 0) % 360;
  if (angle != 0) im = img.copyRotate(im, angle: angle);
  final rect = spec['cropRect'];
  if (rect is List && rect.length == 4 && rect.every((v) => v is num && v.isFinite)) {
    final x = ((rect[0] as num).clamp(0, 1) * im.width).floor().clamp(0, im.width - 1).toInt();
    final y = ((rect[1] as num).clamp(0, 1) * im.height).floor().clamp(0, im.height - 1).toInt();
    final right = ((rect[2] as num).clamp(0, 1) * im.width).ceil().clamp(x + 1, im.width).toInt();
    final bottom = ((rect[3] as num).clamp(0, 1) * im.height).ceil().clamp(y + 1, im.height).toInt();
    return img.copyCrop(im, x: x, y: y, width: right - x, height: bottom - y);
  }
  final inset = (spec['crop'] as num? ?? 0).clamp(0, .4);
  final x = (im.width * inset).floor(), y = (im.height * inset).floor();
  if (x > 0 || y > 0)
    im = img.copyCrop(
      im,
      x: x,
      y: y,
      width: im.width - 2 * x,
      height: im.height - 2 * y,
    );
  return im;
}
