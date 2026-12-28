#!/usr/bin/env bash
# Conecta Cajazo con tu Runia publicada y lo deja escrito en nube.json:
#   bash tool/runia.sh https://TU-DOMINIO CLAVE_PUBLICA
# La clave pública es la que imprime php artisan runia:keys. Nunca uses la de firma.
set -euo pipefail
cd "$(dirname "$0")/.."
URL="${1:-}"; URL="${URL%/}"; CLAVE="${2:-}"
[[ "$URL" =~ ^https://[A-Za-z0-9.-]+$ ]] || { echo "Falta el dominio, así: https://tu-runia.up.railway.app"; exit 1; }
[[ "$CLAVE" =~ ^[A-Za-z0-9_-]{43}$ ]] || { echo "Esa no es la clave pública: debe tener 43 caracteres. Sácala con: php artisan runia:keys"; exit 1; }
[ -f nube.json ] || { echo "No encuentro nube.json. Ejecuta esto en tu carpeta de Cajazo."; exit 1; }
codigo() { curl -s -m 25 -o /dev/null -w '%{http_code}' "$1" || true; }
estado=$(codigo "$URL/api/v1/health")
[ "$estado" = 200 ] || { echo "Runia no responde bien en $URL (código $estado). Revisa Deploy Logs en Railway. No cambié nada."; exit 1; }
estado=$(codigo "$URL/api/v1/app/plans?product=cajazo")
[ "$estado" = 200 ] || { echo "Runia responde, pero falta registrar Cajazo (código $estado). No cambié nada."; exit 1; }
python3 - "$URL" "$CLAVE" <<'P'
import json, sys
with open('nube.json', encoding='utf-8') as f: datos = json.load(f)
datos['RUNIA_URL'], datos['RUNIA_PUBLIC_KEY'] = sys.argv[1:3]
with open('nube.json', 'w', encoding='utf-8') as f: json.dump(datos, f, ensure_ascii=False, indent=2); f.write('\n')
P
echo "Listo: Cajazo usará $URL. Ahora vuelve a compilar."
