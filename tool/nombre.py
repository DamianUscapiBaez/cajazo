#!/usr/bin/env python3
"""Cambia el nombre que ve la gente: python3 tool/nombre.py "Cajita"

No toca el paquete de Android, los datos ni las licencias."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FEATURES = ROOT / 'lib/app/app_features.dart'

def main():
    new = ' '.join(sys.argv[1:]).strip()
    if not re.fullmatch(r'[A-Za-zÁÉÍÓÚÑáéíóúñ0-9][A-Za-zÁÉÍÓÚÑáéíóúñ0-9 ]{1,23}', new):
        sys.exit('Escribe el nombre así: python3 tool/nombre.py "Cajita" (letras y números, hasta 24).')
    text = FEATURES.read_text(encoding='utf-8')
    old = re.search(r"appName = '([^']+)'", text).group(1)
    FEATURES.write_text(text.replace(f"appName = '{old}'", f"appName = '{new}'"), encoding='utf-8')
    # Android se busca por su lugar: esa carpeta puede traer un nombre anterior.
    for path, pattern, value in (
        ('android/app/src/main/AndroidManifest.xml', r'(<application\b[^>]*?android:label=")[^"]*', new),
        ('android/app/src/release/AndroidManifest.xml', r'(android:label=")[^":]*(?=: avisos)', new),
        ('android/app/src/main/kotlin/com/pospro/pos_pro/MainActivity.kt', r'("title"\) \?: ")[^"]*', new),
    ):
        file = ROOT / path
        if file.is_file():
            source = file.read_text(encoding='utf-8')
            file.write_text(re.sub(pattern, lambda m: m.group(1) + value, source, count=1, flags=re.S), encoding='utf-8')
    names = re.compile(r'\b(' + '|'.join(sorted({re.escape(old), 'Cajazo'})) + r')\b')
    for path in ('web/index.html', 'web/manifest.json', 'windows/runner/main.cpp', 'windows/runner/Runner.rc',
                 'tienda/publicar/index.html', 'tienda/ficha.md', 'tienda/ficha-play.md'):
        file = ROOT / path
        if file.is_file():
            source = file.read_text(encoding='utf-8')
            # Windows guarda los datos en una carpeta con el ProductName: ese no se toca.
            file.write_text(''.join(line if 'ProductName' in line else names.sub(new, line)
                for line in source.splitlines(keepends=True)), encoding='utf-8')
    subprocess.run([sys.executable, str(ROOT / 'tool/preparar_play.py'), '--paginas'], check=True)
    print(f'Listo: la aplicación ahora se llama {new}. Vuelve a compilar y sube la página otra vez.')

if __name__ == '__main__':
    main()
