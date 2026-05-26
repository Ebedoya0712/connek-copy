#!/usr/bin/env bash
# Falla si existe un Color(0xFF...) inline fuera de los archivos de tokens.
# Uso: tools/check_tokens.sh
# Hook recomendado: husky / lefthook pre-commit, o paso de CI.

set -euo pipefail

cd "$(dirname "$0")/.."

ALLOWED='lib/core/theme/ck_tokens.dart|lib/core/theme/app_tokens.dart'
PATTERN='Color\(0x[0-9A-Fa-f]{6,8}\)'

# Solo archivos staged si corremos como hook; full repo si no.
if [ "${1:-}" = "--staged" ]; then
  FILES=$(git diff --cached --name-only --diff-filter=ACM | grep -E '\.dart$' || true)
else
  FILES=$(find lib -name '*.dart' -type f)
fi

[ -z "$FILES" ] && exit 0

VIOLATIONS=$(echo "$FILES" | xargs grep -nE "$PATTERN" 2>/dev/null | grep -vE "$ALLOWED" || true)

if [ -n "$VIOLATIONS" ]; then
  echo "ERROR: colores inline detectados fuera de los tokens del design system."
  echo "Mueve cada valor a CkColors (lib/core/theme/ck_tokens.dart) y consume el token."
  echo ""
  echo "$VIOLATIONS"
  exit 1
fi

# Colors.* literal también está prohibido (excepto transparent + shade(...) explícito).
COLORS_PATTERN='Colors\.(black|white|grey|red|blue|green|yellow|orange|purple|pink|amber|teal|cyan|indigo|lime|brown)\b'
COLOR_VIOLATIONS=$(echo "$FILES" | xargs grep -nE "$COLORS_PATTERN" 2>/dev/null | grep -vE "$ALLOWED" || true)

if [ -n "$COLOR_VIOLATIONS" ]; then
  echo "ERROR: uso de Colors.* literal de Flutter fuera de los tokens."
  echo "Usa CkColors. Permitido: Colors.transparent."
  echo ""
  echo "$COLOR_VIOLATIONS"
  exit 1
fi

echo "OK: ningún color inline fuera de los tokens."
