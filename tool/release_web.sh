#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SUPABASE_URL:?Define la URL HTTPS de Supabase}"
: "${SUPABASE_ANON_KEY:?Define la clave pública anon/publishable de Supabase}"
case "$SUPABASE_URL" in https://*) ;; *) echo "Usa HTTPS"; exit 1;; esac
case "$SUPABASE_ANON_KEY" in sb_secret_*) echo "Nunca uses una clave secreta en el cliente"; exit 1;; esac
flutter pub get
flutter analyze
flutter test
flutter build web --release --dart-define="SUPABASE_URL=$SUPABASE_URL" --dart-define="SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY" "$@"
python3 tool/stamp_web.py build/web
rm -rf deploy/web
mkdir -p deploy/web
cp -a build/web/. deploy/web/
printf 'Archivos web: deploy/web/ (publicar sobre HTTPS)\n'
