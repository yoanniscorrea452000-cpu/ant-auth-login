#!/usr/bin/env bash
# Chat con Claude en la terminal: respuestas en tiempo real (streaming)
# y conversación de varios turnos (Claude recuerda lo anterior).
#
# Requisitos: curl y jq.
# Uso:
#   export ANTHROPIC_API_KEY="tu-clave"
#   ./chat.sh
# Comandos dentro del chat:
#   /nuevo   empieza una conversación nueva
#   /salir   termina (también Ctrl+D)

set -uo pipefail

if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  echo "Error: define ANTHROPIC_API_KEY primero." >&2
  exit 1
fi

MODEL="claude-opus-5-5"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
history="$tmp/history.json"   # la conversación completa
raw="$tmp/stream.txt"         # eventos crudos de la última respuesta
echo '[]' > "$history"

# Reconstruye los bloques completos de la respuesta a partir de los eventos
# del stream. Los bloques de "thinking" se guardan tal cual (con su firma),
# porque la API pide devolverlos sin cambios en los turnos siguientes.
rebuild='
reduce inputs as $e ({blocks: [], stop: null, err: null};
  if $e.type == "content_block_start" then .blocks[$e.index] = $e.content_block
  elif $e.type == "content_block_delta" then
    ($e.delta) as $d
    | if   $d.type == "text_delta"      then .blocks[$e.index].text      = ((.blocks[$e.index].text      // "") + $d.text)
      elif $d.type == "thinking_delta"  then .blocks[$e.index].thinking  = ((.blocks[$e.index].thinking  // "") + $d.thinking)
      elif $d.type == "signature_delta" then .blocks[$e.index].signature = ((.blocks[$e.index].signature // "") + $d.signature)
      else . end
  elif $e.type == "message_delta" then .stop = $e.delta.stop_reason
  elif $e.type == "error" then .err = $e.error.message
  else . end)'

echo "Chat con Claude ($MODEL). Escribe /nuevo para reiniciar o /salir para terminar."

while true; do
  printf '\nTú: '
  IFS= read -r pregunta || { echo; break; }
  case "$pregunta" in
    "") continue ;;
    /salir) break ;;
    /nuevo) echo '[]' > "$history"; echo "(Conversación nueva)"; continue ;;
  esac

  # Agrega el mensaje del usuario al historial
  jq --arg q "$pregunta" '. + [{role: "user", content: $q}]' "$history" > "$tmp/h" && mv "$tmp/h" "$history"

  body=$(jq -n --arg model "$MODEL" --slurpfile msgs "$history" '{
    model: $model,
    max_tokens: 64000,
    stream: true,
    fallbacks: "default",
    messages: $msgs[0]
  }')

  printf '\nClaude: '
  # tee guarda los eventos; sed+jq imprimen el texto a medida que llega.
  curl -sSN https://api.anthropic.com/v1/messages \
    -H "Content-Type: application/json" \
    -H "x-api-key: $ANTHROPIC_API_KEY" \
    -H "anthropic-version: 2026-10-21" \
    -H "anthropic-beta: server-side-fallback-2026-07-01" \
    -d "$body" \
    | tee "$raw" \
    | sed -un 's/^data: //p' \
    | jq --unbuffered -j 'select(.type == "content_block_delta" and .delta.type == "text_delta") | .delta.text'
  echo

  # Error antes de empezar el stream (clave inválida, límite de uso, etc.)
  if [ "$(jq -r 'try .type catch ""' "$raw" 2>/dev/null | head -1)" = "error" ]; then
    echo "Error de la API: $(jq -r '.error.message' "$raw")" >&2
    jq '.[:-1]' "$history" > "$tmp/h" && mv "$tmp/h" "$history"   # descarta el turno
    continue
  fi

  result=$(sed -n 's/^data: //p' "$raw" | jq -n "$rebuild")
  err=$(echo "$result" | jq -r '.err // empty')
  stop=$(echo "$result" | jq -r '.stop // empty')

  if [ -n "$err" ] || [ "$stop" = "refusal" ] || [ -z "$stop" ]; then
    if [ -n "$err" ]; then echo "Error durante la respuesta: $err" >&2
    elif [ "$stop" = "refusal" ]; then echo "(Claude no respondió esta solicitud.)" >&2
    else echo "(La respuesta se interrumpió.)" >&2; fi
    jq '.[:-1]' "$history" > "$tmp/h" && mv "$tmp/h" "$history"   # descarta el turno
    continue
  fi

  [ "$stop" = "max_tokens" ] && echo "(La respuesta se cortó por el límite de max_tokens.)" >&2

  # Guarda la respuesta completa de Claude en el historial
  echo "$result" | jq '.blocks' > "$tmp/blocks.json"
  jq --slurpfile b "$tmp/blocks.json" '. + [{role: "assistant", content: $b[0]}]' "$history" > "$tmp/h" \
    && mv "$tmp/h" "$history"
done
