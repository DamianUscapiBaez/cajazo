#!/usr/bin/env bash
# Compila la web en modo local (sin nube) y la deja lista en deploy/web/.
# Acepta opciones de Flutter, por ejemplo: --dart-define=ENABLE_PDF_WEB=false
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter build web --release "$@"
python3 tool/stamp_web.py build/web
rm -rf deploy/web
mkdir -p deploy/web
cp -a build/web/. deploy/web/
printf 'Archivos web: deploy/web/ (publicar sobre HTTPS)\n'
