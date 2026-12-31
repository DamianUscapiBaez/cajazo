"""Partes comunes de la página web: cabecera, pie, guías y archivos para buscadores.
Se usa desde preparar_play.py; no hace falta ejecutarlo aparte."""
import html
import json
import re
from datetime import date

VERSION = __import__("datetime").datetime.now().strftime('%Y%m%d%H%M')  # Cambia el enlace de los estilos: nadie ve los anteriores.
MESES = 'enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre'.split()
ENLACES = (('./#dia', 'Cómo funciona'), ('./#negocios', 'Negocios'), ('./#funciones', 'Funciones'), ('./#planes', 'Planes'), ('./#guias', 'Guías'), ('./#preguntas', 'Preguntas'), ('./#descargar', 'Descargar'))
ICONOS = {
    'celular': 'M7 2h10a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zM11 18h2',
    'nube': 'M7 19a5 5 0 0 1-.6-9.960A6.500 6.500 0 0 1 19 11a4 4 0 0 1-1 8z',
    'ojo': 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM3 3l18 18',
    'borrar': 'M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6',
    'regalo': 'M4 10h16v11H4zM3 6h18v4H3zM12 6v15M12 6C9 6 7 5 7 3.500S11 2 12 6c1-4 5-4 5-2.500S15 6 12 6z',
    'recibo': 'M6 2h12v20l-3-2-3 2-3-2-3 2zM9 7h6M9 11h6',
    'clave': 'M8 11a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM11 12l9-9M16 7l3 3',
    'copia': 'M4 4h12l4 4v12H4zM8 4v5h7V4M8 20v-6h8v6',
}

def icono(nombre):
    return (f'<svg viewBox="0 0 24 24" width="30" height="30" fill="none" stroke="currentColor" stroke-width="2" '
            f'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="{ICONOS[nombre]}"/></svg>')

def cabecera(nombre):
    enlaces = ''.join(f'<a href="{u}">{t}</a>' for u, t in ENLACES)
    return (f'<header class="barra"><div class="ancho"><a class="marca" href="./"><img src="img/icono-cajita.png" alt="" width="40" height="40">{nombre}</a>\n'
            f'  <nav class="ancha" aria-label="Principal">{enlaces}</nav>\n'
            f'  <details class="menu"><summary aria-label="Menú"><span></span></summary><nav aria-label="Menú">{enlaces}</nav></details></div></header>')

def pie(nombre, correo):
    return f'''<footer><div class="ancho"><div><a class="marca" href="./"><img src="img/icono-cajita.png" alt="" width="44" height="44">{nombre}</a><p>Punto de venta para negocios pequeños.<br>Un producto de Runia, hecho en Perú.</p></div>
  <nav aria-label="Guías"><strong>Guías</strong>{''.join(f'<a href="{g["ruta"]}">{g["corto"]}</a>' for g in GUIAS)}</nav>
  <nav aria-label="Ayuda"><strong>Ayuda</strong><a href="mailto:{correo}">{correo}</a><a href="terminos">Términos y condiciones</a><a href="privacidad">Privacidad</a><a href="eliminar-cuenta">Eliminar cuenta</a></nav></div></footer>'''

def cabeza(sitio, ruta, titulo, descripcion, datos=None, tipo='website'):
    e = html.escape
    url = f'{sitio}/{ruta}'
    ld = f'\n<script type="application/ld+json">{json.dumps(datos, ensure_ascii=False)}</script>' if datos else ''
    return f'''<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(titulo)}</title>
<meta name="description" content="{e(descripcion)}">
<link rel="canonical" href="{url}">
<meta name="robots" content="index,follow,max-image-preview:large">
<meta property="og:type" content="{tipo}"><meta property="og:locale" content="es_PE"><meta property="og:site_name" content="@NOMBRE@">
<meta property="og:title" content="{e(titulo)}"><meta property="og:description" content="{e(descripcion)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{sitio}/img/compartir-cajita.png"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="@NOMBRE@, punto de venta para bodegas y tiendas">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#3db9ff">
<link rel="icon" href="img/icono-cajita.png"><link rel="apple-touch-icon" href="img/icono-cajita.png">
<link rel="preload" href="letras/titulos.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="estilos.css?v={VERSION}">{ld}'''

def documento(sitio, ruta, nombre, correo, titulo, descripcion, h1, entrada, dibujo, cuerpo, datos=None, tipo='website', antes=''):
    texto = f'''<!doctype html>
<html lang="es-PE">
<head>
{cabeza(sitio, ruta, titulo, descripcion, datos, tipo)}
</head>
<body>
<a class="saltar" href="#contenido">Ir al contenido</a>
{cabecera('@NOMBRE@')}
<main id="contenido">
<div class="tapa"><div class="ancho"><div><h1>{h1}</h1><p class="guia">{entrada}</p>{antes}</div>{dibujo}</div><div class="mesa" aria-hidden="true"></div></div>
{cuerpo}
</main>
{pie('@NOMBRE@', correo)}
</body>
</html>
'''
    return texto.replace('@NOMBRE@', nombre)

CAJITA = '<img class="cajita" src="img/cajita-saluda.svg" width="134" height="138" alt="">'

def legal(sitio, ruta, nombre, correo, titulo, descripcion, entrada, resumen, secciones, extra=''):
    ancla = lambda t: re.sub(r'[^a-z0-9]+', '-', t.lower().translate(str.maketrans('áéíóúñ', 'aeioun')).replace('@nombre@', 'app')).strip('-')
    hoy = date.today()
    corto = ''.join(f'<li>{icono(i)}<p><strong>{a}</strong>{b}</p></li>' for i, a, b in resumen)
    indice = ''.join(f'<li><a href="#{ancla(t)}">{t}</a></li>' for t, _ in secciones)
    cuerpo = ''.join(f'<section id="{ancla(t)}"><h2>{t}</h2>{c}</section>' for t, c in secciones)
    return documento(sitio, ruta, nombre, correo, titulo, descripcion, titulo.replace(' de @NOMBRE@', ''), entrada, CAJITA,
        f'<div class="ancho"><ul class="encorto">{corto}</ul>{extra}<div class="legal"><nav class="indice" aria-label="En esta página"><strong>En esta página</strong><ol>{indice}</ol></nav><div class="lectura">{cuerpo}</div></div></div>',
        antes=f'<p class="fecha">Actualizado el {hoy.day} de {MESES[hoy.month - 1]} de {hoy.year}</p>')

def _movil(contenido, titulo):
    return f'<div class="movil" aria-hidden="true"><b>{titulo}</b><div class="toldo"></div><div class="hoja">{contenido}</div></div>'

PASOS_ELIMINAR = f'''<section class="pasos-dibujo"><h2>Desde la aplicación, en tres pasos</h2><p class="guia">Necesitas Internet y haber entrado con tu cuenta.</p>
<ol><li>{_movil('<i>Mi cuenta</i><u><s></s><em>tucorreo@gmail.com</em></u><i>Mi negocio</i><u><s></s><em>Datos del negocio</em></u><u><s></s><em>Métodos de pago</em></u>', 'Ajustes')}<h3>Abre Ajustes</h3><p>Entra desde el menú. Arriba verás «Mi cuenta».</p></li>
<li>{_movil('<u><s></s><em>Guardar copia ahora</em></u><u><s></s><em>Recuperar copia</em></u><u class="marca-aqui"><s></s><em>Eliminar mi cuenta</em></u><u><s></s><em>Cerrar sesión</em></u>', 'Ajustes')}<h3>Toca «Eliminar mi cuenta»</h3><p>Si quieres conservar tus datos, exporta antes una copia.</p></li>
<li>{_movil('<i>tucorreo@gmail.com</i><small>Se borran para siempre tu cuenta, tu copia y tus fotos.</small><q>ELIMINAR</q><strong>Eliminar mi cuenta</strong>', 'Eliminar mi cuenta')}<h3>Escribe ELIMINAR y confirma</h3><p>Se borra en ese momento y no se puede deshacer.</p></li></ol>
<p class="nota">Son dibujos de referencia; tu pantalla puede verse un poco distinta.</p></section>'''

# ── Guías: responden lo que la gente busca. Sin precios ni datos que cambien. ──
GUIAS = [
 {'ruta': 'punto-de-venta-para-bodegas', 'corto': 'Punto de venta para bodegas', 'img': 'ventas', 'alt': 'Pantalla de venta de @NOMBRE@ con productos y precios',
  'titulo': 'Punto de venta para bodegas: cómo elegir uno | @NOMBRE@',
  'desc': 'Qué necesita de verdad el punto de venta de una bodega: vender rápido, controlar stock, anotar fiado y funcionar sin Internet. Guía para elegir.',
  'h1': 'Punto de venta para bodegas: qué mirar antes de elegir',
  'entrada': 'Una bodega vende muchas cosas pequeñas y muy rápido. Esto es lo que más se nota en el mostrador.',
  'partes': [
   ('Qué es un punto de venta', '<p>Es el sistema donde registras cada venta. Suma los productos, calcula el vuelto, descuenta lo vendido del inventario y guarda todo para el cierre del día. Antes era una computadora con caja registradora. Hoy puede ser una aplicación en tu celular.</p>'),
   ('Lo que una bodega sí necesita', '<ul><li><strong>Cobrar en segundos.</strong> Con cola en la puerta nadie espera. Leer el código de barras con la cámara evita buscar el producto por nombre.</li><li><strong>Vender por peso.</strong> Arroz, azúcar o menestras se venden por kilo, medio kilo o por monto.</li><li><strong>Anotar el fiado.</strong> Con el nombre del cliente, cuánto debe y cada pago que hace.</li><li><strong>Separar las formas de pago.</strong> Efectivo, Yape, Plin y tarjeta, para que la caja cuadre.</li><li><strong>Funcionar sin Internet.</strong> Si se cae la señal, tienes que poder seguir vendiendo.</li></ul>'),
   ('¿Celular o computadora?', '<p>Si atiendes en un solo mostrador, un celular Android alcanza: ya tiene cámara para leer códigos y no gastas en equipos. Una impresora Bluetooth pequeña es opcional. La computadora conviene cuando tienes varias cajas o mucho personal.</p>'),
   ('Pregunta esto antes de pagar', '<ol><li>¿Lo puedo probar con mis propios productos?</li><li>¿Qué pasa con mis datos si dejo de pagar?</li><li>¿Puedo exportar mis ventas y mi lista de productos?</li><li>¿Cuántos equipos incluye el precio?</li><li>¿Emite comprobantes electrónicos, si mi negocio los necesita?</li></ol>'),
   ('Cómo lo resuelve @NOMBRE@', '<p>@NOMBRE@ cubre la venta, el stock, el fiado y la caja desde el celular, y funciona sin Internet. La pruebas 15 días con todas las funciones. Si no contratas un plan, puedes seguir viendo y exportando tus datos.</p><p><strong>Ten en cuenta:</strong> sus comprobantes son internos. No emite boletas ni facturas electrónicas.</p>')]},
 {'ruta': 'inventario-tienda-de-ropa', 'corto': 'Inventario para tienda de ropa', 'img': 'inventario', 'alt': 'Inventario de @NOMBRE@ con existencias por producto',
  'titulo': 'Inventario para tienda de ropa: tallas y colores | @NOMBRE@',
  'desc': 'Cómo llevar el inventario de una tienda de ropa o calzado por talla y color: qué registrar, cómo poner códigos y saber qué volver a comprar.',
  'h1': 'Inventario para tienda de ropa: tallas y colores en orden',
  'entrada': 'Decir «quedan 20 polos» no ayuda si el cliente quiere talla M en negro. En ropa se cuenta cada combinación.',
  'partes': [
   ('Cuenta por combinación, no por modelo', '<p>Un polo en 4 tallas y 3 colores son 12 productos distintos para tu stock. Si solo llevas el total, verás que hay mercadería y aun así perderás ventas, porque lo que queda no es lo que piden.</p>'),
   ('Qué registrar de cada prenda', '<ul><li><strong>Modelo:</strong> un nombre corto que todos usen igual, como «Polo básico».</li><li><strong>Talla y color:</strong> siempre escritos de la misma forma. «Negro» y «negro oscuro» terminan separados.</li><li><strong>Costo y precio:</strong> las tallas grandes a veces cuestan más.</li><li><strong>Cantidad:</strong> lo que tienes de esa talla y ese color.</li></ul>'),
   ('Ponle un código a cada combinación', '<p>Con un código por talla y color, al cobrar se descuenta la prenda correcta. Si la ropa no trae código de barras, puedes usar uno propio.</p><p class="ejemplo"><strong>Ejemplo:</strong> POLO-NEG-M para un polo negro talla M. Se entiende a simple vista.</p>'),
   ('Mira qué tallas se acaban primero', '<p>Casi siempre hay dos o tres tallas que vuelan y otras que se quedan. Revisa tus ventas antes de comprar: pide más de las que salen y menos de las que se acumulan, aunque el proveedor venda el paquete parejo.</p>'),
   ('Registra los cambios', '<p>Si un cliente cambia la M por la L, entra una prenda y sale otra. Anota las dos. Es la causa más común de que el inventario de una tienda de ropa no cuadre.</p>'),
   ('Cómo lo resuelve @NOMBRE@', '<p>En @NOMBRE@ activas las características que usas, como talla y color, y creas cada variante con su propio stock, precio y código. Al vender eliges la que se lleva el cliente y se descuenta solo esa. Cada una puede tener su aviso de stock mínimo.</p>')]},
 {'ruta': 'control-de-inventario', 'corto': 'Control de inventario', 'img': 'inventario', 'alt': 'Inventario de @NOMBRE@ con existencias y lotes',
  'titulo': 'Control de inventario para una tienda pequeña | @NOMBRE@',
  'desc': 'Aprende a llevar el inventario de tu bodega o tienda paso a paso: conteo inicial, stock mínimo, vencimientos y kardex, sin complicarte.',
  'h1': 'Cómo llevar el inventario de una tienda pequeña',
  'entrada': 'No necesitas contar todo cada semana. Necesitas un buen comienzo y anotar lo que entra y lo que sale.',
  'partes': [
   ('Empieza por lo que más vendes', '<p>No intentes registrar toda la tienda en una noche. Elige los 30 o 50 productos que más salen. Anota nombre, precio de venta, lo que te costó y cuántos tienes. Agrega el resto poco a poco, por estante.</p>'),
   ('Pon un stock mínimo', '<p>Es la cantidad en la que debes volver a comprar. Una forma simple de calcularlo: ventas por día multiplicadas por los días que demora tu proveedor, y un poco más por si acaso.</p><p class="ejemplo"><strong>Ejemplo:</strong> vendes 4 bolsas de arroz al día y el proveedor demora 3 días. 4 × 3 = 12, más 3 de reserva: tu mínimo es 15.</p>'),
   ('Anota también lo que no es venta', '<p>El inventario deja de cuadrar por lo que nadie escribe: productos rotos, vencidos, lo que consume la familia o una compra que no se registró. Cada entrada o salida debe tener su motivo. Ese historial se llama <strong>kardex</strong>.</p>'),
   ('Cuida las fechas de vencimiento', '<p>Lácteos, embutidos y snacks se compran por lotes, y cada lote vence en una fecha distinta. Pon adelante lo que vence antes y revisa esa lista una vez por semana.</p>'),
   ('Cuenta por partes', '<p>En vez de cerrar un día entero, cuenta un estante cada vez. Si lo contado no coincide con lo registrado, corrige y busca la causa mientras todavía te acuerdas.</p>'),
   ('Cómo lo resuelve @NOMBRE@', '<p>Cada venta descuenta sola del stock. Pones un mínimo por producto y te avisa cuando queda poco. También maneja lotes con vencimiento, variantes y el kardex de cada producto. Si ya tienes tu lista, puedes importarla en un archivo CSV.</p>')]},
 {'ruta': 'cuaderno-de-fiados', 'corto': 'Cuaderno de fiados', 'img': 'resumen', 'alt': 'Resumen de @NOMBRE@ con el total por cobrar', 'pos': '90%',
  'titulo': 'Cuaderno de fiados: cómo llevarlo y cobrar mejor | @NOMBRE@',
  'desc': 'Cómo anotar el fiado de tu tienda sin perder plata: qué escribir, cuánto fiar, cómo registrar abonos y cómo cobrar sin pelear con el vecino.',
  'h1': 'Cómo llevar el cuaderno de fiados sin perder plata',
  'entrada': 'Fiar ayuda a tener clientes fieles. El problema empieza cuando no está claro quién debe, cuánto y desde cuándo.',
  'partes': [
   ('Qué anotar cada vez', '<ul><li>Nombre completo y un teléfono. «La señora de la esquina» no sirve en tres meses.</li><li>Fecha y qué se llevó, no solo el total.</li><li>Cuándo dijo que iba a pagar.</li><li>Cada abono, con su fecha, y el saldo que queda.</li></ul>'),
   ('Pon tus reglas antes de fiar', '<p>Decide un monto máximo por cliente y no fíes más hasta que baje la deuda. Dilo desde el primer día y con todos igual: así no parece algo personal.</p>'),
   ('Registra los abonos en el momento', '<p>La mayoría de discusiones no son por la deuda, sino por un pago que alguien no anotó. Cuando el cliente te dé una parte, regístralo delante de él y dile cuánto le queda.</p>'),
   ('Cómo cobrar sin pelear', '<p>Recuerda la deuda con un dato, no con un reclamo. Por ejemplo:</p><p class="ejemplo">Hola, Rosa. Te paso tu cuenta de la tienda: S/ 18.00 del martes. ¿Pasas hoy o el viernes?</p><p>Un mensaje corto y con opciones funciona mejor que pedirlo delante de otros clientes.</p>'),
   ('El fiado también es plata tuya', '<p>Si vendiste S/ 300 y fiaste S/ 100, en tu caja solo hay S/ 200. Separar lo cobrado de lo que te deben evita gastar plata que todavía no tienes.</p>'),
   ('Cómo lo resuelve @NOMBRE@', '<p>Al cobrar eliges venta a crédito y el cliente. @NOMBRE@ guarda qué se llevó, suma lo que debe y descuenta cada abono. En «Por cobrar» ves la lista completa y el total que falta.</p>')]},
]

def guia(g, sitio, nombre, correo, whatsapp):
    url = f'{sitio}/{g["ruta"]}'
    datos = {'@context': 'https://schema.org', '@graph': [
        {'@type': 'Article', 'headline': g['h1'], 'description': g['desc'], 'inLanguage': 'es-PE', 'mainEntityOfPage': url,
         'image': f'{sitio}/img/compartir-cajita.png', 'dateModified': date.today().isoformat(),
         'author': {'@type': 'Organization', 'name': 'Runia'}, 'publisher': {'@type': 'Organization', 'name': 'Runia', 'logo': f'{sitio}/img/icono-cajita.png'}},
        {'@type': 'BreadcrumbList', 'itemListElement': [{'@type': 'ListItem', 'position': 1, 'name': '@NOMBRE@', 'item': f'{sitio}/'},
                                                       {'@type': 'ListItem', 'position': 2, 'name': g['corto'], 'item': url}]}]}
    otras = ''.join(f'<a href="{o["ruta"]}">{o["corto"]}</a>' for o in GUIAS if o is not g)
    partes = ''.join(f'<section><h2>{t}</h2>{c}</section>' for t, c in g['partes'])
    cuerpo = f'''<div class="ancho articulo"><article class="lectura">{partes}</article>
<aside><figure class="celular corto"><img loading="lazy" src="img/{g['img']}.webp" width="720" height="1280" alt="{g['alt']}" style="object-position:0 {g.get('pos', '0')}"></figure>
<div class="prueba"><h2>Pruébala en tu tienda</h2><p>15 días gratis, con todas las funciones.</p><a class="boton" href="./#descargar">Descargar gratis</a></div>
<nav aria-label="Más guías"><strong>Sigue leyendo</strong>{otras}</nav></aside></div>'''
    return documento(sitio, g['ruta'], nombre, correo, g['titulo'], g['desc'], g['h1'], g['entrada'], CAJITA, cuerpo, datos, 'article')

def inicio(texto, sitio, nombre, correo):
    """Pone al día la cabeza, el menú y el pie de la portada; el resto se edita a mano."""
    preguntas = [(html.unescape(re.sub('<[^>]+>', '', p)), html.unescape(re.sub('<[^>]+>', '', r)))
                 for p, r in re.findall(r'<summary>(.*?)</summary><p>(.*?)</p></details>', texto, re.S)]
    titulo = '@NOMBRE@: punto de venta para bodegas y tiendas en Perú'
    desc = 'App de ventas para bodegas, tiendas de ropa, ferreterías y más: controla stock por talla, color o peso y cuadra tu caja sin Internet. 15 días gratis.'
    datos = {'@context': 'https://schema.org', '@graph': [
        {'@type': 'Organization', '@id': f'{sitio}/#runia', 'name': 'Runia', 'url': f'{sitio}/', 'logo': f'{sitio}/img/icono-cajita.png', 'email': correo},
        {'@type': 'WebSite', 'name': '@NOMBRE@', 'url': f'{sitio}/', 'inLanguage': 'es-PE', 'publisher': {'@id': f'{sitio}/#runia'}},
        {'@type': 'SoftwareApplication', 'name': '@NOMBRE@', 'applicationCategory': 'BusinessApplication', 'operatingSystem': 'Android, Windows',
         'description': desc, 'inLanguage': 'es-PE', 'image': f'{sitio}/img/compartir-cajita.png', 'publisher': {'@id': f'{sitio}/#runia'},
         'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'PEN', 'description': 'Prueba de 15 días y modo gratis con límites'}},
        {'@type': 'FAQPage', 'mainEntity': [{'@type': 'Question', 'name': p, 'acceptedAnswer': {'@type': 'Answer', 'text': r}} for p, r in preguntas]}]}
    texto = re.sub(r'<html[^>]*>', '<html lang="es-PE">', texto, count=1)
    texto = re.sub(r'<head>.*?</head>', lambda _: f'<head>\n{cabeza(sitio, "", titulo, desc, datos)}\n</head>', texto, count=1, flags=re.S)
    texto = re.sub(r'<header.*?</header>', lambda _: cabecera('@NOMBRE@'), texto, count=1, flags=re.S)
    texto = re.sub(r'<footer.*?</footer>', lambda _: pie('@NOMBRE@', correo), texto, count=1, flags=re.S)
    return texto.replace('@NOMBRE@', nombre)

def publicar(carpeta, sitio, nombre, correo, whatsapp='51942833044'):
    portada = carpeta / 'index.html'
    portada.write_text(inicio(portada.read_text(encoding='utf-8'), sitio, nombre, correo), encoding='utf-8')
    for g in GUIAS:
        (carpeta / f'{g["ruta"]}.html').write_text(guia(g, sitio, nombre, correo, whatsapp), encoding='utf-8')
    hoy = date.today().isoformat()
    rutas = ['', *(g['ruta'] for g in GUIAS), 'privacidad', 'terminos', 'eliminar-cuenta']
    (carpeta / 'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
        ''.join(f'  <url><loc>{sitio}/{r}</loc><lastmod>{hoy}</lastmod></url>\n' for r in rutas) + '</urlset>\n', encoding='utf-8')
    (carpeta / 'robots.txt').write_text(f'User-agent: *\nAllow: /\n\nSitemap: {sitio}/sitemap.xml\n', encoding='utf-8')
    perdida = documento(sitio, '404', nombre, correo, 'Página no encontrada | @NOMBRE@', 'Esta página no existe.', 'Esta página no está',
        'Puede que el enlace haya cambiado.', CAJITA, '<div class="ancho lectura"><p><a class="boton" href="./">Ir al inicio</a></p></div>')
    (carpeta / '404.html').write_text(perdida.replace('index,follow,max-image-preview:large', 'noindex'), encoding='utf-8')
    csp = ("default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; "
           "connect-src https://runia-api.up.railway.app; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
    (carpeta / '_headers').write_text('\n  '.join(['/*', 'X-Content-Type-Options: nosniff', 'Referrer-Policy: strict-origin-when-cross-origin',
        'X-Frame-Options: DENY', 'Strict-Transport-Security: max-age=31536000', 'Permissions-Policy: camera=(), microphone=(), geolocation=()',
        f'Content-Security-Policy: {csp}']) + '\n/letras/*\n  Cache-Control: public, max-age=31536000, immutable\n', encoding='utf-8')
