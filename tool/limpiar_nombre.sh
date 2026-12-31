#!/usr/bin/env bash
# Quita los archivos con el nombre anterior y deja «Cajita» en Android. Se puede repetir.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -f lib/app/widgets/cajito_tour.dart lib/shared/widgets/cajito.dart lib/shared/widgets/cajazo_identity.dart \
  test/cajito_tour_test.dart test/cajazo_identity_test.dart tienda/cajazo-0*.png tienda/publicar/cajazo.css \
  tienda/publicar/img/icono.png tienda/publicar/img/compartir.png android/app/src/main/res/drawable/ic_stat_cajazo.xml
python3 tool/nombre.py "Cajita" >/dev/null
# La clave de firma es la misma: solo cambia el nombre del archivo.
P=android/key.properties
if [ -f "$P" ]; then
  viejo="$(sed -n 's/^[[:space:]]*storeFile[[:space:]]*=[[:space:]]*//p' "$P" | head -n 1 | tr -d '\r')"
  case "$viejo" in /*) ruta="$viejo" ;; *) ruta="android/$viejo" ;; esac
  nuevo="$(dirname "$ruta")/cajita.jks"
  if [ "$(basename "$ruta")" = cajazo.jks ] && [ -f "$ruta" ] && [ ! -e "$nuevo" ]; then
    cp -p "$ruta" "$nuevo"; cp -p "$P" "$P.anterior"
    sed -i -E '/^[[:space:]]*storeFile[[:space:]]*=/s#cajazo\.jks#cajita.jks#' "$P"
    cmp -s "$ruta" "$nuevo" && rm "$ruta" "$P.anterior"
    echo "Clave de firma: ahora se llama cajita.jks"
  fi
fi
grep -o 'android:label="[^"]*"' android/app/src/main/AndroidManifest.xml | head -1
echo "Listo."
