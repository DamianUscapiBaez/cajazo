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
    return f'''<!doctype html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)}</title>
<style>
:root{{color-scheme:light dark}} *{{box-sizing:border-box}} body{{margin:0;font:17px/1.65 system-ui,sans-serif;background:#f4f7fa;color:#16364b}} main{{max-width:760px;margin:32px auto;padding:36px;background:#fff;border:1px solid #dbe5eb;border-radius:16px}} h1{{line-height:1.2;font-size:2rem}} h2{{font-size:1.15rem;margin-top:28px}} a{{color:#176b82;overflow-wrap:anywhere}} p{{margin:8px 0}} footer{{margin-top:32px;font-size:.9rem;color:#456171}} @media(max-width:600px){{main{{margin:0;border:0;border-radius:0;padding:24px}}}} @media(prefers-color-scheme:dark){{body{{background:#101820;color:#e4edf2}}main{{background:#16242f;border-color:#30434d}}a{{color:#9fdde5}}footer{{color:#b7cad6}}}}
</style></head><body><main><header><p>Cajazo · Runia</p><h1>{html.escape(title)}</h1></header>{body}<footer>Información para usuarios de Cajazo.</footer></main></body></html>'''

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
            ('Cuenta y nube', '<p>Al registrarte por correo o Google, el proveedor de autenticación procesa datos '
             'de cuenta y acceso. Supabase aloja el servicio de cuentas y datos remotos. Las copias que subas pueden '
             'contener la información completa del negocio. Si habilitas eventos, se transmiten metadatos de actividad '
             'y fecha. Si publicas un catálogo, su contenido está disponible para visitantes. '
             'Si habilitas cobros de pedidos, el proveedor de pagos y el servidor procesan datos necesarios del pedido '
             'y confirmación de pago según el servicio configurado.</p>'),
            ('Seguridad y eliminación', '<p>El código utiliza HTTPS para los servicios remotos; las copias privadas '
             'y eventos de cuenta usan controles de acceso por propietario. No compartas tus credenciales. '
             'Conservamos la información de la cuenta mientras se use el servicio y tramitamos solicitudes '
             f'de eliminación de cuenta y sus datos mediante <a href="{delete}">esta página</a>. '
             'Si existiera una obligación legítima de conservar datos concretos, se informará al solicitante.</p>'),
        ])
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
    mailto = 'mailto:' + quote(contact, safe='@') + '?subject=' + quote('Solicitud de eliminación de cuenta Cajazo')
    return page('Eliminar cuenta y datos de Cajazo', [
        ('Solicita la eliminación', f'<p>Escribe a <a href="{html.escape(mailto)}">{html.escape(contact)}</a> '
         'desde el correo asociado a tu cuenta Cajazo. Indica que solicitas eliminar la cuenta y los datos vinculados. '
         'No envíes tu contraseña, ni tokens, ni códigos de verificación. Te solicitaremos únicamente los datos '
         'necesarios para verificar tu identidad.</p>'),
        ('Qué se elimina', '<p>Tras verificar la identidad, Runia tramita la eliminación de la cuenta de autenticación, '
         'copias remotas, eventos, catálogos vinculados y demás registros asociados. Si existe una obligación legítima '
         'de conservar ciertos datos, se informará al solicitante. Se confirmará el resultado por correo.</p>'),
        ('Datos en tu dispositivo', '<p>Exporta una copia antes si necesitas conservar información. Elimina los datos '
         'locales y las copias que guardaste externamente desde sus respectivos controles.</p>'),
        ('Privacidad', f'<p><a href="{html.escape(config["CAJAZO_PRIVACY_URL"])}">Política de privacidad</a>.</p>')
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
    elif config.get('SUPABASE_URL') or config.get('SUPABASE_ANON_KEY'):
        raise ValueError('No incluyas claves de Supabase en el modo local.')
    if not (PUBLIC / 'privacidad.html').is_file() or (mode == 'true' and not (PUBLIC / 'eliminar-cuenta.html').is_file()):
        raise ValueError('Faltan las páginas legales generadas. Vuelve a ejecutar el asistente.')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--modo', choices=['local', 'nube'], default='local')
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
        'CAJAZO_SUPPORT_EMAIL': email((args.correo or input('Correo público de soporte: ')).strip()),
        'CAJAZO_PRIVACY_URL': https_url((args.url_privacidad or input('URL HTTPS pública de la política: ')).strip()),
    }
    if args.modo == 'nube':
        config.update({
            'CAJAZO_DELETION_URL': https_url((args.url_eliminacion or input('URL HTTPS pública para eliminar cuenta: ')).strip()),
            'SUPABASE_URL': https_url(os.environ.get('SUPABASE_URL', '').strip() or input('URL HTTPS de Supabase: ').strip()),
            'SUPABASE_ANON_KEY': supabase_key(os.environ.get('SUPABASE_ANON_KEY', '').strip() or input('Clave pública anon/publishable: ').strip()),
        })
        if config['CAJAZO_PRIVACY_URL'] == config['CAJAZO_DELETION_URL']:
            raise ValueError('Usa URLs distintas para privacidad y eliminación de cuenta.')
    PUBLIC.mkdir(exist_ok=True)
    (PUBLIC / 'privacidad.html').write_text(render_policy(config), encoding='utf-8')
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
