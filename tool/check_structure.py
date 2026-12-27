#!/usr/bin/env python3
"""Comprueba rutas Dart locales, relación part y ciclos de importación/exportación.
No sustituye flutter analyze ni las pruebas de ejecución.
"""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
lib = root / 'lib'
files = sorted(lib.rglob('*.dart'))
graph = {p: set() for p in files}
errors = []
parts = {}

def resolve(p, uri):
    if uri.startswith('package:pos_pro/'):
        return lib / uri.removeprefix('package:pos_pro/')
    if ':' not in uri:
        return (p.parent / uri).resolve()
    return None

for p in files:
    for kind, uri in re.findall(r"^\s*(import|export|part of|part)\s+['\"]([^'\"]+)['\"]", p.read_text(), re.M):
        target = resolve(p, uri)
        if target is None:
            continue
        if not target.is_file():
            errors.append(f'{p.relative_to(root)}: ruta inexistente {uri}')
        elif kind == 'part':
            parts[target] = p
        elif kind in ('import', 'export'):
            graph[p].add(target)
for p in files:
    m = re.search(r"^part of ['\"]([^'\"]+)['\"]", p.read_text(), re.M)
    if m and parts.get(p) != resolve(p, m[1]):
        errors.append(f'{p.relative_to(root)}: part sin biblioteca correspondiente')
    if p in parts and not m:
        errors.append(f'{p.relative_to(root)}: falta part of')
# Incluye dependencias de la biblioteca principal, no aristas part-of inversas.
for child, parent in parts.items():
    graph[parent].update(graph.get(child, ()))
visited, active = set(), set()
def visit(p):
    if p in active:
        errors.append(f'Ciclo de importación/exportación: {p.relative_to(root)}')
        return
    if p in visited:
        return
    active.add(p)
    for target in graph.get(p, ()):
        visit(target)
    active.remove(p)
    visited.add(p)
for p in files:
    visit(p)
print(f'{len(files)} archivos Dart; {len(parts)} archivos part.')
if parts:
    errors.append('No se permiten archivos part en lib/.')
features = (lib / 'app/app_features.dart').read_text()
version = re.search(r'^version: (\S+)\+(\d+)', (root / 'pubspec.yaml').read_text(), re.M)
if f"appVersion = '{version[1]}'" not in features or f'appBuild = {version[2]};' not in features:
    errors.append('appVersion y appBuild no coinciden con pubspec.yaml')
if any(p.is_dir() for p in lib.rglob('legacy')):
    errors.append('No se permiten carpetas legacy en lib/.')
for error in errors:
    print(error)
if errors:
    raise SystemExit(1)
print('Rutas, relaciones part y grafo de importaciones locales: OK.')
