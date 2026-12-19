#!/usr/bin/env bash
# Envía una pregunta a Claude por la API de Anthropic y muestra la respuesta.
#
# Requisitos: curl y jq.
# Uso:
#   export ANTHROPIC_API_KEY="tu-clave"
#   ./claude.sh "¿Cuál es la capital de Francia?"

set -euo pipefail

if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  echo "Error: define ANTHROPIC_API_KEY primero." >&2
  exit 1
fi

pregunta="${1:-Hola, Claude. Preséntate en una frase.}"

# jq arma el JSON para que las comillas y acentos de la pregunta no lo rompan.
body=$(jq -n --arg q "$pregunta" '{
  model: "claude-opus-5-5",
  max_tokens: 16000,
  fallbacks: "default",
  messages: [{role: "user", content: $q}]
}')

response=$(curl -sS https://api.anthropic.com/v1/messages \
  -H "Content-Type: application/json" \
  -H "x-api-key: $ANTHROPIC_API_KEY" \
  -H "anthropic-version: 2026-10-21" \
  -H "anthropic-beta: server-side-fallback-2026-07-01" \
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
