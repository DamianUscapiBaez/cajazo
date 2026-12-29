// GUÍA DE MANTENIMIENTO: Implementación del servicio public catalog. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajazo | Publicación y consulta del catálogo público; no es un sistema completo de pedidos.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/catalog/services/catalog_payload.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/form_fields.dart';

/// Publicación y consulta del catálogo público; no es un sistema completo de pedidos.
mixin PublicCatalogModule on WorkspaceState {
  @override
  Widget publicCatalogCard(List<Data> items) {
    final company = s.data['company'] as Data;
    final link = company['catalogLink'] as String? ?? '';
    return panel([
      section('Enlace público del catálogo'),
      const Text(
        'Publica una copia de tus productos visibles y comparte el enlace. Los cambios y recortes se actualizan al publicar de nuevo. No se publican costos, Kardex ni clientes.',
      ),
      if (link.isNotEmpty) SelectableText(link),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          action(
            link.isEmpty ? 'Publicar catálogo' : 'Actualizar catálogo',
            Icons.language,
            () => run(() => publishCatalog(items)),
          ),
          if (link.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link));
                toast('Enlace copiado');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copiar'),
            ),
          if (link.isNotEmpty)
            OutlinedButton.icon(
              onPressed: AppFeatures.pdfAvailable ? () => run(() => catalogQr(link)) : null,
              icon: const Icon(Icons.qr_code),
              label: const Text('Compartir QR'),
            ),
          if (link.isNotEmpty)
            OutlinedButton(
              onPressed: () => run(unpublishCatalog),
              child: const Text('Retirar publicación'),
            ),
        ],
      ),
      if (cloudUser == null)
        const Text(
          'Para publicar en la web necesitas iniciar sesión con una cuenta.',
        ),
    ]);
  }

  /// Envía los datos públicos del catálogo a Supabase; requiere una cuenta y configuración de nube.
  @override
  Future<void> publishCatalog(List<Data> items) async {
    if (cloudUser == null || cloud == null) {
      toast('Inicia sesión en Ajustes para publicar tu catálogo.');
      return;
    }
    final company = s.data['company'] as Data;
    final d = await form(
      'Publicar catálogo',
      [const F('base', 'URL de tu $appName web (HTTPS)')],
      initial: {
        'base':
            company['catalogBase'] ??
            (kIsWeb
                ? Uri.base.replace(query: '', fragment: '').toString()
                : ''),
      },
      check: (v) {
        final uri = Uri.tryParse(v['base'] as String);
        return uri == null ||
                uri.scheme != 'https' ||
                uri.host.isEmpty ||
                uri.userInfo.isNotEmpty
            ? 'Usa la URL HTTPS de tu web desplegada'
            : null;
      },
      submit: 'Publicar',
    );
    if (d == null || !mounted) return;
    if (!await confirm(
      '¿Publicar el catálogo?',
      detail: 'Cualquiera con el enlace verá nombres, precios, fotos y tu contacto comercial.',
      action: 'Publicar',
      icon: Icons.public,
    ))
      return;
    final payload = publicCatalogPayload(company, items);
    if (utf8.encode(jsonEncode(payload)).length > 6000000) {
      toast('El catálogo supera 6 MB. Reduce el tamaño de las fotografías.');
      return;
    }
    final row = await cloud!
        .from('pos_catalogs')
        .upsert({
          'owner': cloudUser!.id,
          'payload': payload,
        }, onConflict: 'owner')
        .select('id')
        .single();
    final url = Uri.parse(d['base'])
        .replace(
          queryParameters: {'catalog': row['id'] as String},
          fragment: '',
        )
        .toString();
    await save(() {
      company['catalogBase'] = d['base'];
      company['catalogLink'] = url;
    });
    toast('Catálogo publicado');
  }

  /// Retira la publicación del catálogo público.
  @override
  Future<void> unpublishCatalog() async {
    if (cloudUser == null || cloud == null) return;
    if (!await confirm('¿Desactivar el enlace público?', action: 'Desactivar')) return;
    await cloud!.from('pos_catalogs').delete().eq('owner', cloudUser!.id);
    await save(() => (s.data['company'] as Data).remove('catalogLink'));
    toast('Publicación retirada');
  }
}
