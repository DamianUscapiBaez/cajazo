// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';

// Caché acotada: reutiliza los bytes entre reconstrucciones del catálogo.
// No altera las imágenes persistidas ni conserva fotos sin límite.
final _photoBytes = <String, Uint8List>{};
int _photoCacheSize = 0;
const _photoCacheLimit = 4 * 1024 * 1024;

Uint8List? _decodePhoto(String data) {
  if (data.isEmpty) return null;
  final cached = _photoBytes.remove(data);
  if (cached != null) {
    _photoBytes[data] = cached;
    return cached;
  }
  try {
    final bytes = base64Decode(data.startsWith('data:') ? data.split(',').last : data);
    final weight = bytes.length + data.length * 2;
    if (weight <= _photoCacheLimit) {
      while (_photoBytes.isNotEmpty &&
          (_photoCacheSize + weight > _photoCacheLimit || _photoBytes.length >= 64)) {
        final key = _photoBytes.keys.first;
        _photoCacheSize -= _photoBytes.remove(key)!.length + key.length * 2;
      }
      _photoBytes[data] = bytes;
      _photoCacheSize += weight;
    }
    return bytes;
  } catch (_) {
    return null;
  }
}

/// Libera las fotos decodificadas cuando el sistema avisa que falta memoria.
void clearPhotoCache() {
  _photoBytes.clear();
  _photoCacheSize = 0;
}

/// Imagen guardada en Base64 (logo, QR, galería). Reutiliza los bytes entre
/// reconstrucciones y se decodifica al tamaño en que se muestra.
class StoredImage extends StatelessWidget {
  final String raw;
  final double? width, height;
  final int cacheWidth;
  final Widget fallback;
  const StoredImage(this.raw, {super.key, this.width, this.height,
    this.cacheWidth = 400, this.fallback = const Icon(Icons.broken_image_outlined)});

  @override
  Widget build(BuildContext context) {
    final bytes = _decodePhoto(raw);
    return bytes == null ? fallback : Image.memory(bytes,
      width: width, height: height, fit: BoxFit.contain, cacheWidth: cacheWidth,
      errorBuilder: (_, _, _) => fallback);
  }
}

/// Foto del producto o, si no tiene, un mosaico con sus dos primeras letras.
/// El color depende del nombre: el mismo producto se ve igual en toda la app.
class ProductArt extends StatelessWidget {
  final Data product;
  final int cacheWidth;
  const ProductArt(this.product, {super.key, this.cacheWidth = 400});

  @override
  Widget build(BuildContext context) {
    final decoded = _decodePhoto((product['image'] ?? '').toString());
    if (decoded != null) {
      return Image.memory(decoded, fit: BoxFit.cover, cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined));
    }
    final name = '${product['groupName'] ?? product['name'] ?? ''}'.trim();
    final letters = name.characters.take(2).toString().trim();
    final (soft, strong) =
        productTints[name.codeUnits.fold<int>(0, (a, b) => a + b) % productTints.length];
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? strong.withValues(alpha: .55) : soft,
      child: Center(child: FractionallySizedBox(
        widthFactor: .62,
        heightFactor: .46,
        child: FittedBox(child: letters.isEmpty
            ? Icon(Icons.inventory_2_outlined, color: dark ? soft : strong)
            : ExcludeSemantics(child: Text(
                letters[0].toUpperCase() + letters.substring(1).toLowerCase(),
                style: displayType(40, color: dark ? soft : strong, height: 1),
              ))),
      )),
    );
  }
}

Widget photo(Data p, {double size = 52}) => ClipRRect(
  borderRadius: BorderRadius.circular(AppRadius.md),
  child: SizedBox.square(
    dimension: size,
    child: ProductArt(p, cacheWidth: (size * 2).round()),
  ),
);
