#!/usr/bin/env python3
"""Sella el service worker con la versión y los archivos reales de la compilación.

Uso: python3 tool/stamp_web.py build/web
Sin este paso la web funciona, pero solo con conexión.
"""
from hashlib import sha256
from pathlib import Path
import json
import sys

web = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/web')
worker = web / 'pos_offline.js'
SKIP_NAMES = {'pos_offline.js', 'flutter_service_worker.js', '.last_build_id', 'NOTICES'}
SKIP_ENDS = ('.map', '.symbols', '.gz', '.br')


def needed(path: Path) -> bool:
    name = path.relative_to(web).as_posix()
    if path.name in SKIP_NAMES or name.endswith(SKIP_ENDS):
        return False
    # Motores alternativos que esta compilación (dart2js + CanvasKit) no utiliza.
    return not (name.startswith('canvaskit/') and
                ('skwasm' in name or 'wimp' in name or 'experimental' in name))


if not worker.is_file() or not (web / 'main.dart.js').is_file():
    raise SystemExit(f'No se encontró una compilación web en {web}. Ejecuta antes flutter build web --release')
text = worker.read_text(encoding='utf-8')
if "'__BUILD__'" not in text or '/*__FILES__*/' not in text:
    raise SystemExit('pos_offline.js ya está sellado. Vuelve a compilar antes de sellar.')

files = sorted(p for p in web.rglob('*') if p.is_file() and needed(p))
digest = sha256()
for path in files:
    digest.update(path.relative_to(web).as_posix().encode())
    digest.update(path.read_bytes())
build = digest.hexdigest()[:16]
names = ','.join(json.dumps(p.relative_to(web).as_posix()) for p in files)
worker.write_text(
    text.replace("'__BUILD__'", json.dumps(build)).replace('/*__FILES__*/', names),
    encoding='utf-8')
size = sum(p.stat().st_size for p in files) / 1_048_576
print(f'Versión web {build}: {len(files)} archivos sin conexión ({size:.1f} MB).')
