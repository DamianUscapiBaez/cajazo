#!/usr/bin/env bash
# Muestra lo que pide Google para entrar sin abrir el navegador (Linux):
#   bash tool/google.sh
# Solo lee tu clave de firma. No la cambia ni muestra la contraseña.
set -euo pipefail
cd "$(dirname "$0")/.."
PROP=android/key.properties
[ -f "$PROP" ] || { echo "No encuentro $PROP. Ejecuta esto en la carpeta de Cajita que tiene tu clave."; exit 1; }
leer() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$PROP" | head -n 1 | tr -d '\r'; }
JKS=$(leer storeFile); case "$JKS" in /*) ;; *) JKS="android/$JKS" ;; esac
[ -f "$JKS" ] || { echo "No encuentro tu clave: $JKS"; exit 1; }

herramienta=$(command -v keytool || true)
if [ -z "$herramienta" ] && command -v flutter >/dev/null; then
  echo "Buscando el Java que usa Flutter…"
  java=$(flutter doctor -v 2>/dev/null | grep -o '/.*/bin/java' | head -1 || true)
  if [ -n "$java" ] && [ -x "$(dirname "$java")/keytool" ]; then herramienta="$(dirname "$java")/keytool"; fi
fi
[ -n "$herramienta" ] || { echo "Falta Java. Instálalo con: sudo apt install openjdk-17-jre-headless"; exit 1; }

CLAVE=$(leer storePassword); export CLAVE
SHA=$(LC_ALL=C "$herramienta" -J-Duser.language=en -list -v -keystore "$JKS" -alias "$(leer keyAlias)" \
  -storepass:env CLAVE 2>/dev/null | sed -n 's/^[[:space:]]*SHA1:[[:space:]]*//p' | head -n 1 || true)
[ -n "$SHA" ] || { echo "No pude leer la clave. Revisa la contraseña en $PROP."; exit 1; }
echo
echo "Copia esto en Google Cloud > Clientes > Crear cliente > Android:"
echo
echo "  Nombre del paquete:  com.runia.cajita"
echo "  Huella SHA-1:        $SHA"
