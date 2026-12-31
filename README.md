# Cajita · POS PRO

Punto de venta para bodegas y pequeños negocios, hecho en Flutter. Un producto de **NURIA**.

Versión **1.49.0+99** · Android y Web · Los datos se guardan en el equipo y funciona sin Internet.

**Contenido**

- [Cajita · POS PRO](#cajita--pos-pro)
  - [1. Empezar](#1-empezar)
  - [2. Actualizar sin perder datos](#2-actualizar-sin-perder-datos)
  - [3. Publicar](#3-publicar)
    - [Android](#android)
    - [Google Play](#google-play)
    - [Web](#web)
    - [Opciones al compilar](#opciones-al-compilar)
  - [4. Qué hace la app](#4-qué-hace-la-app)
    - [Yape y Plin](#yape-y-plin)
    - [Cotizaciones y crédito](#cotizaciones-y-crédito)
    - [Productos, variantes y lotes](#productos-variantes-y-lotes)
    - [Impresoras](#impresoras)
  - [5. Dónde está cada cosa](#5-dónde-está-cada-cosa)
  - [6. Reglas de diseño](#6-reglas-de-diseño)
    - [Color](#color)
    - [Formato](#formato)
    - [Qué pieza usar](#qué-pieza-usar)
  - [7. Reglas de datos](#7-reglas-de-datos)
  - [8. Límites que debes conocer](#8-límites-que-debes-conocer)
  - [9. Si algo falla](#9-si-algo-falla)
  - [10. Revisión antes de publicar](#10-revisión-antes-de-publicar)
  - [11. Versiones](#11-versiones)
  - [12. Todos los comandos](#12-todos-los-comandos)
    - [Preparar](#preparar)
    - [Revisar](#revisar)
    - [Compilar cuidando la RAM (Linux)](#compilar-cuidando-la-ram-linux)
    - [Publicar](#publicar)
    - [Ejecutar](#ejecutar)

---

## 1. Empezar

Necesitas Flutter con el SDK de Dart que indica `pubspec.yaml`. Desde la carpeta del proyecto:

```bash
flutter pub get                  # descarga lo necesario
flutter run --release -d R5CN20KZNHK      # celular, rápido de verdad
flutter run --release -d web-server       # web, rápida de verdad
```

Para otro celular o tablet, mira su ID con `flutter devices` y cámbialo en el comando.

Si cambiaron sonidos, íconos o código de Android, cierra la app y vuelve a ejecutar `flutter run`. La recarga rápida no basta.

Comprobar el código:

```bash
flutter analyze
flutter test
```

## 2. Actualizar sin perder datos

> **Antes de actualizar o desinstalar, exporta tu copia.** Está en **Ajustes → Datos y seguridad → Exportar copia**. Elige una contraseña, anótala y guarda el archivo `.cajita` fuera del equipo: contiene ventas, clientes y existencias.

1. Descomprime el ZIP en una carpeta nueva.
2. Ejecuta `flutter pub get` y luego `flutter run`.
3. Abre la app y revisa productos, ventas y clientes.

Los datos se pierden de vista, o se borran, si haces esto:

| Acción | Qué pasa |
| --- | --- |
| Desinstalar la app | Android borra los datos guardados. |
| Cambiar el identificador `com.runia.cajita` | Android la toma como otra app, sin tus datos. |
| Cambiar la clave de firma | No se puede instalar encima de la versión anterior. |
| Cambiar el dominio, puerto o protocolo de la web | El navegador abre una base vacía. La anterior sigue en la dirección antigua. |

## 3. Publicar

### Android

1. Copia `deploy/key.properties.example` a `android/key.properties`.
2. Crea tu clave con el comando que trae ese archivo y completa los datos.
3. Genera los APK:

```bash
flutter build apk --release --split-per-abi
```

Sin la clave, el APK sale sin firmar. Guarda una copia del `.jks`: sin él no podrás actualizar la app ya instalada. No lo compartas ni lo subas a un repositorio.

### Google Play

Sigue [PUBLICAR_GOOGLE_PLAY.md](PUBLICAR_GOOGLE_PLAY.md). Con la clave lista y las páginas legales configuradas mediante `python3 tool/preparar_play.py`, `bash tool/celular.sh tienda` genera el `.aab`. En `tienda/` están el ícono, el gráfico y los textos de la ficha. El asistente genera la política en `tienda/publicar/`. Cuando la nube esté lista, usa `--modo nube`. Cada actualización necesita un número mayor después del `+` en `pubspec.yaml`.

### Web

```bash
bash tool/build_deploy.sh     # modo local, sin nube
bash tool/release_web.sh      # con Supabase; pide SUPABASE_URL y SUPABASE_ANON_KEY
```

El resultado queda en `deploy/web/` y se publica sobre HTTPS. Usa siempre estos comandos: preparan el modo sin conexión y el aviso de versión nueva. Necesitan Python 3. Hay un ejemplo de servidor en `deploy/nginx.conf`.

### Opciones al compilar

| Opción | Por defecto | Para qué sirve |
| --- | --- | --- |
| `ENABLE_PDF_WEB` | `true` | Ver, descargar e imprimir PDF en la web. |
| `ENABLE_WEB_CATALOG` | `false` | Catálogo web. Actívalo cuando tengas un dominio HTTPS. |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY` | vacío | Cuenta y eventos en la nube. |

Ejemplo: `flutter build web --release --dart-define=ENABLE_PDF_WEB=false`

Nunca pongas claves privadas ni `service-role` dentro de la app.

## 4. Qué hace la app

| Módulo | Detalle |
| --- | --- |
| **Punto de venta** | Carrito, venta por unidad, peso o litro, descuentos, pago mixto, crédito y lector de códigos. |
| **Caja** | Apertura, movimientos, cierre e historial. |
| **Inventario** | Entradas, salidas, Kardex, variantes, lotes y vencimientos. |
| **Cotizaciones** | Tres diseños de PDF. Se convierten en venta. |
| **Por cobrar** | Créditos y abonos por cliente. |
| **Contactos** | Clientes y proveedores. |
| **Documentos** | Tickets, catálogo PDF, rótulos de envío y etiquetas con código de barras. |
| **Reportes** | Ventas por período, vendedor y método de pago. |

### Yape y Plin

Al cobrar se muestra tu QR y puedes anotar el código de seguridad o el número de operación. Sale en el recibo y se busca en Historial. En **Ajustes, Métodos de pago** se activa la lectura de avisos de Yape y Plin: el pago aparece al cobrar, también en la web o en otro celular con la misma cuenta. Si no se puede comprobar, se guarda una foto y la venta queda **Por confirmar** en Historial.

### Licencias con Runia

El plan va con el **correo** de la cuenta: se vende a ese correo en el panel y la app lo encuentra sola, también en otro celular. La clave queda para quien usa Cajita como invitado. Sin Internet se sigue vendiendo hasta 15 días. Para que funcione, Runia necesita `RUNIA_ACCOUNTS_URL` y `RUNIA_ACCOUNTS_KEY`, con los mismos valores que `SUPABASE_URL` y `SUPABASE_ANON_KEY`.

Se activan al compilar con estos datos en `nube.json`. Sin ellos, Cajita no limita nada.

| Dato | Qué es |
| --- | --- |
| `RUNIA_URL` | Dirección de Runia Control, sin `/api` |
| `RUNIA_PUBLIC_KEY` | Lo que imprime `php artisan runia:keys`. Es pública |
| `RUNIA_WHATSAPP` | Opcional: cambia el WhatsApp donde se piden las claves |

Con Runia ya publicada, esto comprueba que responda y escribe los dos primeros:

```bash
bash tool/runia.sh https://TU-DOMINIO CLAVE_PUBLICA
```

La página para clientes está en `tienda/publicar/` y lee los planes de Runia: crear o cambiar un plan en el panel la actualiza sola. Se publica subiendo **toda** la carpeta a Cloudflare. El WhatsApp y el enlace de descarga se ponen al final de `index.html`, en `AJUSTES`.

El nombre de la aplicación se cambia en un solo paso: `python3 tool/nombre.py "Nombre"`. El paquete, los datos y las licencias no cambian.

Las prácticas de «Aprende con Cajita» usan la aplicación real con datos inventados. Sus pasos están en `lib/features/learn/guides.dart` y se comprueban con `flutter test test/practice_test.dart`.

La prueba de 15 días empieza en el equipo al crear el negocio, con cuenta o como invitado y aunque no haya Internet. Al conectarse se registra en Runia, que descuenta los días ya usados y reconoce a quien ya tuvo su prueba. Al terminar, o si desactivas la licencia, todos siguen en modo gratis (5 ventas al día y 10 productos, en `license_service.dart`); ver no tiene límite, y cada archivo se exporta y cada copia se restaura una vez al día. La app consulta a Runia una vez al día, la primera vez que se abre con Internet; «Volver a comprobar» lo hace al momento. El SDK está en `packages/runia`.

### Cotizaciones y crédito

- Guardar una cotización no mueve stock ni caja.
- Al convertirla en venta se cobran los **precios vigentes** y se revisa el stock.
- Cambiar el diseño preferido afecta solo a las cotizaciones nuevas.
- No se da crédito a «Público general».
- Un cliente con historial no se elimina ni se renombra; sus demás datos sí se editan.

Los diseños se guardan con las claves `Clásica`, `Minimal` y `Profesional`. No las cambies.

### Productos, variantes y lotes

- Cada variante tiene su propio código, precio y stock. Punto de venta las agrupa.
- Con lotes, salen primero los que vencen antes (FEFO) o los más antiguos (FIFO).
- Sin lotes, se usa el costo promedio.
- Cambiar un precio o costo no modifica las ventas anteriores.

### Impresoras

Se configuran en **Ajustes → Impresión y comprobantes**: papel de 58 mm, 80 mm o A4, y de 1 a 5 copias.

- **Android:** impresoras térmicas Bluetooth Classic (SPP). Empareja, busca, conecta e imprime una prueba. El ticket directo sale sin logo ni tildes.
- **Web y Windows:** se usa la ventana de impresión del sistema.
- **No compatible:** Bluetooth LE, AirPrint ni protocolos propios de cada marca.
- «Conectada» indica que hay conexión, no que el papel salió.
- Reintentar la impresión no duplica la venta.

## 5. Dónde está cada cosa

```text
lib/
  main.dart                 Inicio
  app/
    theme.dart              Colores, medidas, botones y tarjetas
    app_layout.dart         Formato celular/tablet o web
    app_features.dart       Funciones que se activan al compilar
    shell.dart, menu.dart   Navegación
    widgets/                Barra inferior y menú lateral
  data/
    store.dart              Shop: reglas, guardado y copias
  features/                 Un directorio por módulo
    sales/                  Venta, cobro, recibo e historial
    products/  inventory/   Productos, stock, lotes y Kardex
    cash/  credit/          Caja, cotizaciones y créditos
    directories/            Clientes y proveedores
    settings/               Ajustes, negocio, pagos e impresora
    ...                     catalog, shipping, reports, barcodes, etc.
  services/
    documents/              PDF y tickets
    printers/  scanner/     Impresoras y lector
    photos/  sounds/        Fotos y sonidos
    sync/                   Eventos opcionales en la nube
  shared/widgets/           Piezas que usan todas las pantallas
android/.../MainActivity.kt Bluetooth y sonidos en Android
web/pdfjs/                  Visor de PDF, sin Internet
assets/                     Letras y sonidos
test/                       Pruebas
tool/                       Compilar, publicar y revisar
supabase/                   SQL y funciones opcionales
```

**Pantalla nueva:** créala en `lib/features/<módulo>/screens/`, pásale los datos por el constructor y agrégala en `menu.dart` y en `content()` de `shell.dart`. No cambies los números que ya existen en el menú.

## 6. Reglas de diseño

La identidad sale de la bodega: bajo la barra celeste de letras blancas cuelga un **toldo** celeste, blanco y azul oscuro, y los botones son **teclas** de caja registradora.

### Color

| Uso | En el código |
| --- | --- |
| Textos e iconos de acción | `primary` |
| Relleno de botones y selección | `primaryFixed` |
| Texto sobre ese relleno | `onPrimaryFixed` (tinta oscura, nunca blanco) |
| Canto de la tecla | `primaryFixedDim` |
| Vender y cobrar, nada más | `keyYellow` |
| Avisos y deudas / peligro | `statusWarning` / `error` |

No escribas colores, radios ni espacios sueltos: usa `theme.dart`, `AppRadius` y `AppSpace`.

### Formato

- El **APK** usa siempre el formato de celular, también en tablet.
- La **web** en pantalla ancha usa tablas y menú lateral.
- Decide con `AppLayout.desk` o `AppLayout.fits`; no compares anchos a mano.
- Los márgenes salen de `AppSpace.margins`.

### Qué pieza usar

| Necesitas | Usa |
| --- | --- |
| Lista de registros | `RecordTable`: tabla con páginas en web, fichas en celular |
| Buscador, filtros y botones | `PageTools` |
| Filtro corto / lista larga | `FilterBar` / `FilterMenu` |
| Bloques en columnas | `BlockColumns` |
| Dos botones / varios botones | `ButtonPair` / `ButtonGrid` (nunca sueltos en un `Row`) |
| Indicador / estado / nota | `StatCard` / `StatusPill` / `InfoNote` |
| Pantalla vacía | `CajitaEmpty` |
| Ventana o formulario | `adaptiveModal` |
| Pregunta / aviso | `confirmDialog` / `showNotice` |
| Rango de fechas | `pickRange` |
| Ver un PDF | `DocumentPreview` |
| Foto guardada | `ProductArt` o `StoredImage` |
| Sonido | `Sounds.play` |

- Los avisos de «Se creó», «Se actualizó» y «Se eliminó» van solo al crear, editar o eliminar. Los errores siempre se avisan.
- Las animaciones respetan la opción «reducir movimiento» del equipo.
- Las letras son Inter (400 y 700) para leer y Bricolage para títulos e importes.

## 7. Reglas de datos

El camino es siempre: **pantalla → módulo → repositorio o `Shop` → Sembast**.

- Guarda con `save(() { ... })`. Si falla, `Shop.commit` deja todo como estaba.
- No modifiques `s.data` fuera de un guardado.
- Un formulario se cierra solo cuando el guardado salió bien.
- Los productos se identifican por su SKU interno.
- No renombres almacenes, claves ni campos: las bases y copias anteriores dependen de ellos.
- No uses `Image.memory(base64Decode(...))` dentro de `build`: vuelve a leer la foto cada vez y llena la memoria.

Sembast guarda en el almacenamiento de la app en Android y Windows, y en IndexedDB en la web.

## 8. Límites que debes conocer

- **Un solo equipo por negocio.** No hay sincronización de ventas ni stock entre dispositivos. Supabase es opcional y solo cubre cuenta, catálogo y eventos.
- **No es facturación electrónica.** Los comprobantes son internos.
- **Muchos productos:** la pantalla solo dibuja los que se ven, pero al abrir se leen todos con sus fotos. Prueba con tu cantidad real en un celular de poca memoria.
- **Plataformas:** el proyecto trae Android, Web y Windows. No incluye iOS, macOS ni Linux.

## 9. Si algo falla

| Problema | Qué hacer |
| --- | --- |
| La PC se queda sin RAM al compilar | `bash tool/celular.sh debug -d ID` pone un tope de 7 GB y anota el consumo en `memoria.txt`. |
| Quedó mal una compilación | `flutter clean`, `flutter pub get` y vuelve a ejecutar. |
| `Java heap space` | Sube `-Xmx` a `4G` en `android/gradle.properties` y en `tool/celular.sh`. |
| La app se siente pesada | Mide con `flutter run --profile`. El modo debug usa mucha más memoria. |
| No aparece el ícono nuevo | Exporta tu copia, desinstala, instala y restaura. |
| No conecta la impresora | Revisa que sea SPP, que esté encendida, con papel y con permisos. |
| No abre el PDF en web | Comprueba que se publicó la carpeta `pdfjs/`. |

Para reportar un error, copia el mensaje completo con archivo y línea. No borres datos para probar.

**Dependencias que no debes subir sin probar:**

- `path_provider_android` y `shared_preferences_android`: las versiones nuevas compilan código C++.
- `printing`: la 5.15.1 usa pdf.js 5.7.284. Si la cambias, reemplaza también los archivos de `web/pdfjs/`.

## 10. Revisión antes de publicar

El entorno donde se preparó esta entrega no tiene Flutter. Se revisaron la estructura, las importaciones y el ZIP, pero `flutter analyze`, `flutter test` y las compilaciones quedan por ejecutar en tu equipo.

- [ ] `flutter analyze` y `flutter test` sin errores.
- [ ] Restaurar una copia anterior y comprobar ventas, productos y clientes.
- [ ] Abrir caja, vender por unidad y por peso, pagar mixto y cerrar caja.
- [ ] Vender a crédito y registrar un abono.
- [ ] Crear una cotización con cada diseño y convertir una en venta.
- [ ] Registrar un lote con vencimiento y darle salida.
- [ ] Crear, editar y eliminar una categoría, una marca y un cliente.
- [ ] Imprimir un ticket de 58 u 80 mm y un rótulo.
- [ ] Ver y descargar un PDF en la web.
- [ ] Revisar celular, tablet y web, en modo claro y oscuro.
- [ ] Usar la app sin Internet, cerrarla y volver a abrirla.

## 11. Versiones

| Versión | Cambios principales |
| --- | --- |
| **1.49** | El plan va con el correo de la cuenta y se puede pasar a otro celular. |
| **1.48** | Copia cifrada con contraseña, deshacer una restauración y mensajes por WhatsApp. |
| **1.32** | Avisa si la caja no tiene sencillo para el vuelto. |
| **1.31** | Códigos de barras a la vista y en grande. |
| **1.30** | Avisos de inventario con la app cerrada. |
| **1.29** | Editor de fotos: recortar, aclarar y quitar fondo. |
| **1.28** | Google sin navegador y recuperación del negocio desde la cuenta. |
| **1.27** | Nuevo diseño de los datos del negocio, con logo y campos con ícono. |
| **1.26** | Pide los datos del negocio al empezar y permite recuperar una copia. |
| **1.25** | Pantalla de inicio nueva e ID `com.runia.cajazo` para Google Play. |
| **1.24** | Escáner y cambios de pantalla más rápidos. |
| **1.23** | Escáner con cámara, lista y total en una sola pantalla. Barra celeste con letras blancas y toldo de tres colores. |
| **1.22** | Diseño Toldo, colores nuevos, logo e íconos. La tablet conserva el formato del celular. |
| **1.21** | Sonidos, animaciones al vender y calendario de rango en ventana. |
| **1.20** | Filtros con cantidades y tablas con páginas. |
| **1.19** | Tablas en la web, PDF en la web y código de Yape o Plin en la venta. |
| **1.18** | Avisos, confirmaciones y vista de PDF iguales en toda la app. |
| **1.17** | Catálogo PDF con el mismo diseño que Cotizaciones. Catálogo web apagado. |
| **1.16** | Identidad de caja registradora y menor consumo de memoria. |
| **1.15** | Diseño único, pantallas adaptables y actualización correcta de la web sin conexión. |

## 12. Todos los comandos

Ejecútalos desde la carpeta del proyecto, donde está `pubspec.yaml`.

### Preparar

```bash
flutter pub get          # después de descomprimir o cambiar pubspec.yaml
flutter devices          # ver los equipos conectados y su ID
flutter clean            # borrar lo compilado si algo quedó mal
```

### Revisar

```bash
flutter analyze                      # buscar errores en el código
flutter test                         # ejecutar las pruebas
python3 tool/check_structure.py      # revisar archivos e importaciones
```

### Compilar cuidando la RAM (Linux)

```bash
bash tool/celular.sh debug -d R5CN20KZNHK        # abrir en el celular
bash tool/celular.sh limpiar -d R5CN20KZNHK      # borrar lo compilado y abrir
bash tool/celular.sh perfil -d R5CN20KZNHK       # medir el consumo real
bash tool/celular.sh apk                         # APK final de 64 bits
bash tool/celular.sh tienda                      # archivo .aab para Google Play
```

### Publicar

```bash
flutter build apk --release --split-per-abi      # APK para Android
bash tool/build_deploy.sh                        # web local, en deploy/web/
bash tool/release_web.sh                         # web con Supabase
```

### Ejecutar

```bash
# Web
flutter run -d web-server

# Celular Samsung
flutter run -d R5CN20KZNHK
```

## PIN del dueño

En Ajustes, Mi negocio. Se pide para Resumen, Reportes, Ajustes, anular o corregir ventas, cambiar, retirar, importar o exportar productos y sacar existencias. Vender, cobrar, reponer y agregar productos no lo piden. Vive en el equipo (`owner_pin.dart`): se guarda su huella PBKDF2, no viaja en las copias y desde el quinto error hay que esperar cada vez más. Si se olvida, sirve el código de 8 números que se muestra al crearlo; sin ese código no hay forma de quitarlo.

## Publicar una versión para descargar

1. Sube el número en `pubspec.yaml` y en `lib/app/app_features.dart`.
2. Android: `flutter build apk --release --target-platform android-arm,android-arm64 --dart-define-from-file=nube.json`. Queda en `build/app/outputs/flutter-apk/app-release.apk`.
3. Windows: en GitHub, Actions > Windows > Run workflow. Necesita el secreto `NUBE_JSON` con el contenido de `nube.json`. Descarga `Cajita-windows.zip`.
4. En el panel de Runia crea la versión con sus novedades y sube el archivo. Para Windows escribe el número con `-windows` al final.

La página muestra la descarga y la app avisa una vez al día. Usa siempre la misma clave de firma: con otra, Android no deja actualizar.
