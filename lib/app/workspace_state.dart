// GUÍA DE MANTENIMIENTO: Contrato común de los mixins: declara las operaciones que el shell proporciona. No es una base de datos ni una pantalla independiente.
// Contrato de coordinación de los módulos. No importa pantallas ni implementaciones de módulos.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_queue.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/services/sync/live_events.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';

abstract class WorkspaceShell extends StatefulWidget {
  final Shop shop;
  final VoidCallback redraw;
  const WorkspaceShell(this.shop, this.redraw, {super.key});
}

abstract class WorkspaceState extends State<WorkspaceShell> {
  Shop get s => widget.shop;
  ColorScheme get colors => Theme.of(context).colorScheme;
  int page = 1;
  String query = '', category = '', sku = '';
  final cart = <String, num>{};
  final variableProducts = <String, Data>{};
  Data? cartProduct(String code) => variableProducts[code] ?? s.product(code);
  int orderDiscount = 0;
  String orderNote = '';
  String? activeQuote;
  String period = '7 días';
  String reportFrom = '', reportTo = '';
  bool busy = false;
  int productLimit = 12;
  late final PhotoQueue photos;
  late final LiveEvents live;
  bool foreground = true;
  void refresh();
  void go(int n);

  /// Recorrido de Cajito por todas las secciones.
  void startTour();
  void toast(String msg, {NoticeTone? tone});
  Future<bool> save(void Function() edit);
  Future<void> run(Future<void> Function() work);
  Widget accountCard();
  Future<void> importGuest();
  Future<void> cloudBackup();
  Future<void> cloudRestore();
  Future<void> barcodeCenter();
  Future<void> shift(String name);
  Widget register();
  Widget catalog();
  Widget publicCatalogCard(List<Data> items);
  Future<void> publishCatalog(List<Data> items);
  Future<void> unpublishCatalog();
  Widget debtsPage();
  Future<void> saveQuote({String? customer});
  Widget quotesPage();
  Widget dashboard();
  List<F> fields(String k);
  String? blocked(String k, Data? old);
  Future<void> edit(String k, [Data? old]);
  Widget directory(String k, {bool inline = false});
  Widget history(bool purchases);
  Future<void> enqueuePhoto(Data p, PhotoSpec spec);
  Future<void> configurePhoto(Data p);
  Future<void> reviewPhoto(Data job);
  Widget studioPage();
  Future<void> exportProducts();
  Future<void> importProducts();
  Future<void> retireOne(Data p);
  Future<Data?> editProduct({Data? product, String code = '', Data? variantOf});
  Future<void> movement(Data p, {bool purchase = false});
  Future<void> stockMovement(Data p, {bool purchase = false, String? direction});
  Widget search(String hint);
  Widget products({bool inventory = false, bool alert = false});
  Future<void> scanAction({bool receive = false, bool purchase = false});

  /// Escáner de venta con el carrito a la vista. Desde cualquier pantalla.
  Future<void> scanSale();
  void more();
  Widget reports();
  /// [sound] nulo: quien llama ya avisó con otro sonido.
  void addProductToCart(Data p, {AppSound? sound = AppSound.add});
  Widget cartLine(String code, VoidCallback redraw);
  int get total;
  Future<void> quantity(Data p);
  Widget salePage();
  Future<void> checkout({bool credit = false});
  Future<void> variableSale();
  Future<bool> confirm(String msg, {String? detail, String action = 'Confirmar',
    String cancel = 'Cancelar', bool danger = false, IconData? icon});
  Future<void> appearance();
  Future<void> profile(bool printer);
  Widget settings();
  Future<void> newShippingLabel();
  Widget shippingLabelsPage();
  Widget realtimeCard();
  Future<Data?> form(
    String title,
    List<F> fields, {
    Data? initial,
    String? Function(Data)? check,
    String submit = 'Guardar',
    Widget Function(Data)? preview,
    Future<bool> Function(Data)? onSave,
  });
  Future<String?> readCode();
}
