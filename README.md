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

Dentro del chat, `/nuevo` empieza una conversación nueva y `/salir` (o Ctrl+D) termina.

## Notas

- Usan el modelo `claude-opus-5-5`.
- Tienen activado el respaldo automático (`fallbacks: "default"`): si un filtro de seguridad rechaza una solicitud por error, la API la reintenta con otro modelo.
- En el chat, cada turno envía toda la conversación, así que el costo crece con su largo. Usa `/nuevo` al cambiar de tema.
- La conversación del chat no se guarda al cerrarlo.
