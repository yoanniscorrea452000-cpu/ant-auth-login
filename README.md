# ant-auth-login

Scripts de terminal para hablar con Claude usando la API de Anthropic.

| Script | Qué hace |
|---|---|
| `claude.sh` | Envía una sola pregunta y muestra la respuesta. |
| `chat.sh` | Chat interactivo: las respuestas aparecen en tiempo real y Claude recuerda lo anterior. |

## Requisitos

- `curl` y `jq`
- Una clave de API de Anthropic

## Uso

Guarda tu clave en una variable de entorno (nunca en un archivo del repositorio):

```bash
export ANTHROPIC_API_KEY="tu-clave"
```

Da permiso de ejecución a los scripts:

```bash
chmod +x claude.sh chat.sh
```

Una pregunta:

```bash
./claude.sh "¿Cuál es la capital de Francia?"
```

Chat:

```bash
./chat.sh
```

Dentro del chat:

| Comando | Qué hace |
|---|---|
| `/guardar` | Guarda la conversación en `chat-AAAAMMDD-HHMMSS.md`. |
| `/guardar ARCHIVO` | Guarda la conversación en el archivo que indiques. |
| `/nuevo` | Empieza una conversación nueva. |
| `/salir` (o Ctrl+D) | Termina. |

## Opciones

| Opción | Script | Qué hace |
|---|---|---|
| `-m MODELO` | los dos | Elige el modelo. Por defecto: `claude-opus-5-5`. |
| `-g ARCHIVO` | `chat.sh` | Guarda la conversación en `ARCHIVO` después de cada respuesta. |
| `-h` | los dos | Muestra la ayuda. |

También puedes elegir el modelo con la variable `CLAUDE_MODEL`.

Elegir un modelo más barato para una pregunta rápida:

```bash
./claude.sh -m claude-haiku-5-5 "Resume esto en una frase: ..."
```

Chat con Sonnet que se guarda solo:

```bash
./chat.sh -m claude-sonnet-5-5 -g mi-chat.md
```

## Notas

- Las conversaciones se guardan como texto legible (Markdown), solo con lo que escribiste tú y lo que respondió Claude.
- Los archivos `chat-*.md` están en `.gitignore` para no subir conversaciones privadas por error. Si usas otro nombre, revisa antes de hacer commit.
- En los modelos que lo permiten (Opus 5.5, Opus 5, Fable 5.2, Fable 5.1 y Sonnet 5.5), los scripts activan el respaldo automático: si un filtro de seguridad rechaza una solicitud por error, la API la reintenta con otro modelo. En los demás modelos no se activa, porque la API rechazaría la solicitud.
- En el chat, cada turno envía toda la conversación, así que el costo crece con su largo. Usa `/nuevo` al cambiar de tema.
