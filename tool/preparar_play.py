#!/usr/bin/env python3
"""Genera las páginas legales y la configuración de la versión Android.
El modo inicial es local. Activar nube requiere una instalación operativa de
Supabase y atención real a solicitudes de eliminación.
"""
import argparse
import base64
import html
import json
import os
import re
from pathlib import Path
from urllib.parse import quote, urlparse

ROOT = Path(__file__).resolve().parents[1]
STORE = ROOT / 'tienda'
DEFINES = STORE / 'play-defines.json'
PUBLIC = STORE / 'publicar'

# Datos públicos de Cajazo. Se pueden cambiar con --correo y --url-….
MAIL = 'runia.software@gmail.com'
SITE = 'https://cajazo.runia-software.workers.dev'

def saved(key):
    """Dato público de nube.json, si existe."""
    path = ROOT / 'nube.json'
    return str(json.loads(path.read_text(encoding='utf-8')).get(key, '')).strip() if path.is_file() else ''

def https_url(value):
    parsed = urlparse(value)
    if parsed.scheme != 'https' or not parsed.hostname or parsed.username or parsed.password:
        raise ValueError('Usa una URL pública HTTPS válida.')
    if parsed.hostname in ('localhost', '127.0.0.1', 'example.com', 'ejemplo.com') or parsed.hostname.endswith('.local'):
        raise ValueError('Usa el dominio real; no localhost ni un dominio de ejemplo.')
    return value

def email(value):
    if not re.fullmatch(r'[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+', value) or value.endswith(('@example.com', '@ejemplo.com')):
        raise ValueError('Escribe un correo público real de soporte.')
    return value

def supabase_key(value):
    if value.startswith('sb_publishable_') and len(value) > len('sb_publishable_'):
        return value
    try:
        payload = value.split('.')[1]
        info = json.loads(base64.urlsafe_b64decode(payload + '=' * (-len(payload) % 4)))
        if info.get('role') == 'anon':
            return value
    except (ValueError, IndexError, TypeError, UnicodeDecodeError):
        pass
    raise ValueError('Usa solo una clave anon o publishable; nunca service_role o sb_secret.')

def page(title, sections):
    body = '\n'.join(f'<section><h2>{html.escape(heading)}</h2>{content}</section>' for heading, content in sections)
    # Comparte el estilo de la página de Cajazo: publica la carpeta completa.
    return f'''<!doctype html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)}</title><link rel="icon" href="img/icono.png"><link rel="stylesheet" href="cajazo.css"></head>
<body><header class="barra"><div class="ancho"><a class="marca" href="./"><img src="img/icono.png" alt="" width="40" height="40">Cajazo</a></div></header>
<div class="toldo" aria-hidden="true"></div>
<main class="ancho lectura"><h1>{html.escape(title)}</h1>{body}</main></body></html>'''

def render_policy(config):
    contact = html.escape(config['CAJAZO_SUPPORT_EMAIL'])
    mail = 'mailto:' + quote(config['CAJAZO_SUPPORT_EMAIL'], safe='@')
    contact_link = f'<a href="{html.escape(mail)}">{contact}</a>'
    cloud = config['CAJAZO_PLAY_CLOUD'] == 'true'
    sections = [
        ('Responsable y contacto', f'<p>Runia, responsable de Cajazo. Contacto de privacidad: {contact_link}.</p>'),
        ('Datos del negocio', '<p>Cajazo guarda en el dispositivo los productos, ventas, existencias, '
         'clientes, proveedores, caja, usuarios, fotografías y preferencias que registra el comerciante. '
         'Pueden incluir datos de terceros. Usa Cajazo únicamente con los datos que tengas autorización de tratar.</p>'),
        ('Permisos', '<p><strong>Cámara:</strong> lectura de códigos de barras y fotografías de productos. '
         '<strong>Bluetooth:</strong> búsqueda y conexión con impresoras de recibos. Android 11 y anteriores pueden '
         'solicitar ubicación para detectar dispositivos Bluetooth; Cajazo no utiliza la ubicación para seguimiento. '
         '<strong>Internet:</strong> servicios que requieren conexión, como información web, servicios habilitados '
         'y componentes técnicos de Android.</p>'),
        ('Servicios técnicos de terceros', '<p>El lector usa Google ML Kit. El SDK puede enviar a Google datos técnicos, '
         'identificadores de instalación y datos de rendimiento o diagnóstico conforme a su documentación. '
         'Consulta <a href="https://developers.google.com/ml-kit/terms">las condiciones y privacidad de ML Kit</a>. '
         'Android puede realizar copias o transferencias de datos según la configuración del dispositivo y sistema.</p>'),
        ('Exportación y aplicaciones externas', '<p>Los recibos, PDF, copias y otros archivos pueden contener información '
         'privada. Cuando decides exportarlos o compartirlos por otro servicio, ese destino puede procesarlos bajo '
         'sus propias condiciones. Guarda tus copias en un lugar privado.</p>'),
    ]
    if cloud:
        delete = html.escape(config['CAJAZO_DELETION_URL'])
        sections.extend([
            ('Tu cuenta', '<p>La cuenta es opcional: también puedes entrar como invitado. Con Google recibimos tu nombre, '
             'tu correo, tu foto de perfil y el identificador de tu cuenta. Con correo, recibimos el correo y una contraseña cifrada. '
             'Los usamos solo para crear tu cuenta, reconocerte al entrar y darte soporte. No los vendemos, no los usamos para '
             'publicidad y no accedemos a tus correos, contactos ni archivos. Supabase aloja las cuentas.</p>'),
            ('Copia en la nube', '<p>Si inicias sesión y enciendes la copia automática, o tocas «Guardar copia ahora», se guarda en Supabase '
             'una copia completa de tu negocio, con sus fotos, ventas y clientes. Los demás usuarios no pueden verla. '
             'Se envía por HTTPS. Si no la usas, esos datos se quedan en tu dispositivo.</p>'),
            ('Avisos de Yape y Plin', '<p>Es opcional y necesita tu permiso para leer notificaciones. Cajazo solo usa los avisos de pago: '
             'aplicación, importe, nombre de quien paga, código y hora. Si activas la opción de verlos en otro equipo, se '
             'envían a tu cuenta en Supabase y se borran a los dos días. Puedes quitar el permiso en los ajustes de Android.</p>'),
        ])
        sections.append(('Tu licencia', '<p>Para dar la prueba gratis y comprobar tu plan, Cajazo envía a Runia el nombre de tu negocio, '
            'tu correo si iniciaste sesión, el modelo del equipo y un identificador cifrado del equipo y del negocio. '
            'No envía tus ventas, productos ni clientes. El servicio se aloja en Railway.</p>'))
        sections.append(('Eliminar tu cuenta', f'<p>En Cajazo entra a Ajustes y toca «Eliminar mi cuenta», o sigue los pasos de '
            f'<a href="{delete}">esta página</a>. Se borran la cuenta, sus copias y los avisos de pago guardados en la nube. '
            'Conservamos el registro de la licencia para no repetir la prueba gratis y atender tu plan; '
            f'escríbenos a {contact_link} si también quieres que revisemos ese registro.</p>'))
    else:
        sections.append(('Modo local', '<p>Esta versión de Cajazo no habilita registro ni inicio de sesión, '
                         'copias en Supabase, eventos remotos ni publicación de catálogos en la nube. '
                         'Los registros de negocio no se envían a Runia por esas funciones.</p>'))
    sections.extend([
        ('Control de tus datos', '<p>Los datos locales permanecen hasta que los borres o elimines el almacenamiento '
         'de la aplicación. Exporta primero una copia si necesitas conservarlos. Para borrar copias externas, utiliza '
         'los controles de su ubicación de almacenamiento. Para consultas de privacidad, contacta con nosotros.</p>'),
        ('Público y cambios', '<p>Cajazo está dirigido a comerciantes y negocios, no a niños. '
         'Los cambios de esta política se publicarán en esta página.</p>'),
    ])
    return page('Política de privacidad de Cajazo', sections)

def render_deletion(config):
    contact = config['CAJAZO_SUPPORT_EMAIL']
    mailto = 'mailto:' + quote(contact, safe='@') + '?subject=' + quote('Eliminar cuenta de Cajazo')
    return page('Eliminar tu cuenta de Cajazo', [
        ('Desde la aplicación', '<p>Abre Cajazo, entra a Ajustes y toca «Eliminar mi cuenta». Necesitas Internet.</p>'),
        ('Si ya no tienes la aplicación', f'<p>Escribe a <a href="{html.escape(mailto)}">{html.escape(contact)}</a> '
         'desde el correo de tu cuenta, con el asunto «Eliminar cuenta de Cajazo». '
         'No envíes tu contraseña ni códigos de verificación.</p>'),
        ('Qué se elimina', '<p>Tu cuenta, tus copias en la nube con sus fotos y los avisos de pago guardados en ella.</p>'),
        ('Qué se conserva', '<p>El registro de tu licencia: nombre del negocio, correo, equipo y plan. Sirve para no repetir la prueba '
         'gratis y atender tu plan. Puedes pedir por correo que revisemos ese registro.</p>'),
        ('Datos en tu dispositivo', '<p>Exporta una copia antes si la necesitas. Lo que quede en el equipo se borra '
         'desinstalando Cajazo o desde los ajustes de Android.</p>'),
        ('Privacidad', f'<p><a href="{html.escape(config["CAJAZO_PRIVACY_URL"])}">Política de privacidad</a>.</p>')
    ])

def render_terms(config):
    contact = html.escape(config['CAJAZO_SUPPORT_EMAIL'])
    return page('Términos y condiciones de Cajazo', [
        ('Aceptación', '<p>Al usar Cajazo aceptas estos términos. Cajazo es un producto de Runia, para comerciantes mayores de 18 años.</p>'),
        ('Qué es Cajazo', '<p>Es una aplicación para registrar ventas, productos y caja. Los comprobantes que genera son internos: '
         'no son boletas ni facturas electrónicas y no reemplazan tus obligaciones ante SUNAT.</p>'),
        ('Pagos de tus clientes', '<p>Cajazo registra tus cobros, pero no mueve dinero ni garantiza que un pago llegó. '
         'Los avisos de Yape y Plin son una ayuda: comprueba siempre el pago en tu propia aplicación o banco.</p>'),
        ('Prueba gratis y planes', '<p>Puedes probar Cajazo 15 días. La prueba se da una vez por negocio y equipo. '
         'Después puedes contratar un plan. Antes de pagar verás su precio, su duración, cuántos equipos incluye y qué trae. '
'Si tu plan vence no borramos tus datos: puedes verlos y exportarlos, y sigues en el modo gratis, con un límite de ventas al día '
         'y de productos.</p>'),
        ('Tu clave', '<p>La clave de activación es para tu negocio y para la cantidad de equipos de tu plan. '
         'No la vendas ni la compartas. Podemos desactivar una clave usada de forma fraudulenta.</p>'),
        ('Tus datos y tus copias', '<p>Los datos de tu negocio son tuyos. Se guardan en tu dispositivo, así que si se pierde o se daña y '
         'no tienes una copia, puede que no se recuperen. Haz copias de seguridad con frecuencia. Revisa la '
         '<a href="privacidad.html">política de privacidad</a>.</p>'),
        ('Uso correcto', '<p>Usa Cajazo solo para actividades legales y con datos que tengas permiso de registrar. '
         'No intentes alterar la aplicación ni saltarte sus límites.</p>'),
        ('Funcionamiento', '<p>Trabajamos para que Cajazo funcione bien, pero puede tener fallas o interrupciones. '
         'Revisa tus importes, tu stock y tu cierre de caja antes de tomar decisiones.</p>'),
        ('Tus derechos', '<p>Estos términos se rigen por las leyes del Perú y no limitan los derechos que te dan como consumidor.</p>'),
        ('Cambios y contacto', f'<p>Publicaremos aquí cualquier cambio. Si tienes dudas o un reclamo, escríbenos a '
         f'<a href="mailto:{contact}">{contact}</a> o por <a href="https://wa.me/51942833044">WhatsApp</a>.</p>'),
    ])

def validate(config):
    if config.get('CAJAZO_PLAY_RELEASE') != 'true':
        raise ValueError('Configuración de Google Play no válida.')
    email(config.get('CAJAZO_SUPPORT_EMAIL', ''))
    https_url(config.get('CAJAZO_PRIVACY_URL', ''))
    mode = config.get('CAJAZO_PLAY_CLOUD')
    if mode not in ('true', 'false'):
        raise ValueError('Modo de publicación incorrecto.')
    if mode == 'true':
        https_url(config.get('CAJAZO_DELETION_URL', ''))
        https_url(config.get('SUPABASE_URL', ''))
        supabase_key(config.get('SUPABASE_ANON_KEY', ''))
        if not config.get('GOOGLE_WEB_CLIENT_ID'):
            raise ValueError('Falta GOOGLE_WEB_CLIENT_ID en nube.json: sin él no se puede entrar con Google.')
    elif config.get('SUPABASE_URL') or config.get('SUPABASE_ANON_KEY'):
        raise ValueError('No incluyas claves de Supabase en el modo local.')
    if not (PUBLIC / 'privacidad.html').is_file() or (mode == 'true' and not (PUBLIC / 'eliminar-cuenta.html').is_file()):
        raise ValueError('Faltan las páginas legales generadas. Vuelve a ejecutar el asistente.')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--modo', choices=['local', 'nube'], default='nube')
    parser.add_argument('--correo')
    parser.add_argument('--url-privacidad')
    parser.add_argument('--url-eliminacion')
    parser.add_argument('--validar', action='store_true')
    args = parser.parse_args()
    if args.validar:
        validate(json.loads(DEFINES.read_text()))
        print('Configuración de publicación válida.')
        return
    config = {
        'CAJAZO_PLAY_RELEASE': 'true',
        'CAJAZO_PLAY_CLOUD': 'true' if args.modo == 'nube' else 'false',
        'CAJAZO_SUPPORT_EMAIL': email((args.correo or MAIL).strip()),
        'CAJAZO_PRIVACY_URL': https_url((args.url_privacidad or f'{SITE}/privacidad').strip()),
    }
    if args.modo == 'nube':
        config.update({
            'CAJAZO_DELETION_URL': https_url((args.url_eliminacion or f'{SITE}/eliminar-cuenta').strip()),
            'SUPABASE_URL': https_url(os.environ.get('SUPABASE_URL', '').strip() or saved('SUPABASE_URL') or input('URL HTTPS de Supabase: ').strip()),
            'GOOGLE_WEB_CLIENT_ID': saved('GOOGLE_WEB_CLIENT_ID'),
            'SUPABASE_ANON_KEY': supabase_key(os.environ.get('SUPABASE_ANON_KEY', '').strip() or saved('SUPABASE_ANON_KEY') or input('Clave pública anon/publishable: ').strip()),
        })
        if config['CAJAZO_PRIVACY_URL'] == config['CAJAZO_DELETION_URL']:
            raise ValueError('Usa URLs distintas para privacidad y eliminación de cuenta.')
    PUBLIC.mkdir(exist_ok=True)
    (PUBLIC / 'privacidad.html').write_text(render_policy(config), encoding='utf-8')
    (PUBLIC / 'terminos.html').write_text(render_terms(config), encoding='utf-8')
    deletion = PUBLIC / 'eliminar-cuenta.html'
    if args.modo == 'nube':
        deletion.write_text(render_deletion(config), encoding='utf-8')
    elif deletion.exists():
        deletion.unlink()
    validate(config)
    DEFINES.write_text(json.dumps(config, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Configurado:', args.modo)
    print('Publica las páginas de tienda/publicar/ en las URLs que indicaste antes de enviar a revisión.')
    print('Después ejecuta: bash tool/celular.sh tienda')

if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, EOFError, KeyboardInterrupt) as error:
        print('No se preparó la publicación:', error)
        raise SystemExit(1)
