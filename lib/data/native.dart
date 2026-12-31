// GUÍA DE MANTENIMIENTO: Cajita | Apertura de la base local en plataformas nativas.
// Cajita | Apertura de la base local en plataformas nativas.
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Abre el almacenamiento persistente de esta plataforma.
Future<Database> openLocal() async => databaseFactoryIo.openDatabase(
  '${(await getApplicationSupportDirectory()).path}/pos-pro.db',
);
