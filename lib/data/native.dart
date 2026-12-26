// GUÍA DE MANTENIMIENTO: Cajazo | Apertura de la base local en plataformas nativas.
// Cajazo | Apertura de la base local en plataformas nativas.
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Abre el almacenamiento persistente de esta plataforma.
Future<Database> openLocal() async => databaseFactoryIo.openDatabase(
  '${(await getApplicationSupportDirectory()).path}/pos-pro.db',
);
