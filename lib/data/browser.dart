// GUÍA DE MANTENIMIENTO: Cajazo | Apertura de la base local mediante el adaptador web.
// Cajazo | Apertura de la base local mediante el adaptador web.
import 'package:sembast_web/sembast_web.dart';

/// Abre el almacenamiento persistente de esta plataforma.
Future<Database> openLocal() => databaseFactoryWeb.openDatabase('pos-pro');
