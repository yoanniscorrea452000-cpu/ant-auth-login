#!/usr/bin/env bash
# Envía una pregunta a Claude por la API de Anthropic y muestra la respuesta.
#
# Requisitos: curl y jq.
# Uso:
#   export ANTHROPIC_API_KEY="tu-clave"
#   ./claude.sh "¿Cuál es la capital de Francia?"
#   ./claude.sh -m claude-haiku-5-5 "Resume esto en una frase"
#
# Opciones:
#   -m MODELO   modelo a usar (también: variable CLAUDE_MODEL).
#               Por defecto: claude-opus-5-5.

set -euo pipefail

MODEL="${CLAUDE_MODEL:-claude-opus-5-5}"

while getopts ":m:h" opt; do
  case "$opt" in
    m) MODEL="$OPTARG" ;;
    h) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    :) echo "Error: -$OPTARG necesita un valor." >&2; exit 1 ;;
    *) echo "Error: opción desconocida -$OPTARG (usa -h para ver la ayuda)." >&2; exit 1 ;;
  esac
done
shift $((OPTIND - 1))

if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  echo "Error: define ANTHROPIC_API_KEY primero." >&2
  exit 1
fi

pregunta="${1:-Hola, Claude. Preséntate en una frase.}"

# El respaldo automático solo existe en algunos modelos; en los demás
# la API rechazaría la solicitud, así que solo se pide donde funciona.
case "$MODEL" in
  claude-opus-5-5|claude-opus-5|claude-fable-5-2|claude-fable-5-1|claude-sonnet-5-5) fallback=true ;;
  *) fallback=false ;;
esac

# jq arma el JSON para que las comillas y acentos de la pregunta no lo rompan.
body=$(jq -n --arg q "$pregunta" --arg model "$MODEL" --argjson fb "$fallback" '{
  model: $model,
  max_tokens: 16000,
  messages: [{role: "user", content: $q}]
} + (if $fb then {fallbacks: "default"} else {} end)')

beta_header=()
$fallback && beta_header=(-H "anthropic-beta: server-side-fallback-2026-07-01")

response=$(curl -sS https://api.anthropic.com/v1/messages \
  -H "Content-Type: application/json" \
  -H "x-api-key: $ANTHROPIC_API_KEY" \
  -H "anthropic-version: 2026-10-21" \
  ${beta_header[@]+"${beta_header[@]}"} \
  -d "$body")

# Errores de la API (clave inválida, límite de uso, etc.)
if [ "$(echo "$response" | jq -r '.type')" = "error" ]; then
  echo "Error de la API: $(echo "$response" | jq -r '.error.message')" >&2
  exit 1
fi

stop_reason=$(echo "$response" | jq -r '.stop_reason')
if [ "$stop_reason" = "refusal" ]; then
  echo "Claude no respondió esta solicitud (refusal)." >&2
  exit 1
fi

echo "$response" | jq -r '.content[] | select(.type == "text") | .text'

if [ "$stop_reason" = "max_tokens" ]; then
  echo "(La respuesta se cortó por el límite de max_tokens.)" >&2
fi
