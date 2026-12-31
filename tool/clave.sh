#!/usr/bin/env bash
# Prepara la clave de firma para Google Play (Linux). Se usa una sola vez:
#   bash tool/clave.sh
# Crea android/cajita.jks y android/key.properties. Si la clave ya existe no la
# toca: solo comprueba la contraseña y completa key.properties.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
JKS=android/cajita.jks

herramienta=$(command -v keytool || true)
if [ -z "$herramienta" ] && command -v flutter >/dev/null; then
  echo "Buscando el Java que usa Flutter…"
  java=$(flutter doctor -v 2>/dev/null | grep -o '/.*/bin/java' | head -1 || true)
  if [ -n "$java" ] && [ -x "$(dirname "$java")/keytool" ]; then herramienta="$(dirname "$java")/keytool"; fi
fi
[ -n "$herramienta" ] || { echo "Falta Java. Instálalo con: sudo apt install openjdk-17-jre-headless"; exit 1; }

echo "Escribe la contraseña de tu clave. No se ve mientras escribes."
read -rsp "Contraseña: " CLAVE; echo
[[ "$CLAVE" =~ ^[A-Za-z0-9]{6,}$ ]] || { echo "Usa al menos 6 letras o números, sin espacios ni símbolos."; exit 1; }
export CLAVE

if [ -f "$JKS" ]; then
  "$herramienta" -list -keystore "$JKS" -alias cajita -storepass:env CLAVE >/dev/null 2>&1 ||
    { echo "Esa no es la contraseña de la clave que ya existe. No se cambió nada."; exit 1; }
  echo "La clave ya existía y la contraseña es correcta."
else
  read -rsp "Repite la contraseña: " OTRA; echo
  [ "$CLAVE" = "$OTRA" ] || { echo "No coinciden. Vuelve a intentarlo."; exit 1; }
  "$herramienta" -genkeypair -keystore "$JKS" -storetype PKCS12 -alias cajita \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass:env CLAVE -keypass:env CLAVE -dname "CN=Cajita, O=Cajita, C=PE"
  echo "Clave creada."
fi
printf 'storeFile=cajita.jks\nstorePassword=%s\nkeyAlias=cajita\nkeyPassword=%s\n' "$CLAVE" "$CLAVE" > android/key.properties
echo
echo "Listo. Guarda una copia de $JKS y de la contraseña fuera de esta PC."
echo "Ahora genera el archivo: bash tool/celular.sh tienda"
