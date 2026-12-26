#!/usr/bin/env bash
# Compila y abre Cajazo en el celular sin dejar sin memoria a la PC (Linux).
#
#   bash tool/celular.sh            modo debug, con hot reload
#   bash tool/celular.sh limpiar    borra lo compilado y luego abre en debug
#   bash tool/celular.sh perfil     modo perfil: consumo real en el celular
#   bash tool/celular.sh apk        genera el APK final para celulares de 64 bits
#   bash tool/celular.sh tienda    genera el archivo .aab para Google Play
#
# Lo que se escriba después se pasa a Flutter, por ejemplo: -d ID_DEL_CELULAR
# Tope de RAM por defecto: 7G. Para cambiarlo: TOPE=9G bash tool/celular.sh
set -euo pipefail
cd "$(dirname "$0")/.."

TOPE="${TOPE:-7G}"
REGISTRO="memoria.txt"
modo="${1:-debug}"
[ $# -gt 0 ] && shift

limpiar=0
case "$modo" in
  debug)   orden=(flutter run --debug) ;;
  limpiar) orden=(flutter run --debug); limpiar=1 ;;
  perfil)  orden=(flutter run --profile) ;;
  apk)     orden=(flutter build apk --release --target-platform android-arm64) ;;
  tienda)
    if ! grep -Eq '^storePassword=.+' android/key.properties 2>/dev/null || [ ! -f android/cajazo.jks ]; then
      echo "Falta tu clave de firma. Créala con: bash tool/clave.sh"; exit 1
    fi
    orden=(flutter build appbundle --release) ;;
  *) echo "Modo desconocido: $modo. Usa debug, limpiar, perfil, apk o tienda."; exit 2 ;;
esac
command -v flutter >/dev/null || { echo "No encuentro el comando flutter en esta terminal."; exit 1; }

# Compiladores de Gradle y Kotlin que quedaron abiertos de intentos anteriores.
pkill -u "$(id -u)" -f 'org\.gradle\.launcher\.daemon' 2>/dev/null || true
pkill -u "$(id -u)" -f 'KotlinCompileDaemon' 2>/dev/null || true

if [ "$limpiar" = 1 ]; then
  flutter clean
  rm -rf android/.gradle android/.kotlin
  flutter pub get
fi

# Va por línea de comandos porque ~/.gradle/gradle.properties tiene prioridad
# sobre android/gradle.properties y podría volver a subir los límites.
export GRADLE_OPTS='"-Dorg.gradle.jvmargs=-Xmx3G -XX:MaxMetaspaceSize=1G -XX:ReservedCodeCacheSize=256m -XX:+UseSerialGC -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process" -Dorg.gradle.daemon=false -Dorg.gradle.parallel=false -Dorg.gradle.workers.max=2'

# Anota qué programas ocupan la RAM en el momento más apretado.
vigilar() {
  local minimo=999999999 libre
  while true; do
    libre=$(awk '/^MemAvailable/ {print $2}' /proc/meminfo)
    if [ "$libre" -lt "$minimo" ]; then
      minimo=$libre
      {
        echo "Momento con menos RAM libre: $((libre / 1024)) MB ($(date '+%H:%M:%S'))"
        free -m
        echo; echo "MB    PROGRAMA"
        ps -eo rss=,comm= --sort=-rss | head -15 | awk '{m=$1; $1=""; printf "%-5d%s\n", m/1024, $0}'
      } > "$REGISTRO"
    fi
    sleep 2
  done
}
echo "RAM libre al empezar: $(awk '/^MemAvailable/ {print int($2/1024)}' /proc/meminfo) MB"
vigilar & vigia=$!
trap 'kill "$vigia" 2>/dev/null || true' EXIT

# systemd impide que la compilación pase del tope: si falta memoria se corta
# ella sola, en vez de congelar toda la PC.
tope=()
if command -v systemd-run >/dev/null &&
   systemd-run --user --scope --quiet -p MemoryMax="$TOPE" -p MemorySwapMax=2G true 2>/dev/null; then
  tope=(systemd-run --user --scope --quiet -p MemoryMax="$TOPE" -p MemorySwapMax=2G)
  echo "Tope de RAM para compilar: $TOPE"
else
  echo "Aviso: este Linux no permite poner un tope total; solo se limita Gradle."
fi

codigo=0
${tope[@]+"${tope[@]}"} "${orden[@]}" "$@" || codigo=$?
if [ "$codigo" -ne 0 ]; then
  echo; echo "Falló (código $codigo). Copia el error y el contenido de $REGISTRO."
elif [ "$modo" = tienda ]; then
  echo; echo "Sube este archivo a Play Console: build/app/outputs/bundle/release/app-release.aab"
fi
exit "$codigo"
