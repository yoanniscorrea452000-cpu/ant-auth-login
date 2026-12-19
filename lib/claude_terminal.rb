# frozen_string_literal: true

# Código compartido por claude.rb y chat.rb.
require "anthropic"
require "optparse"

# Los textos (y lo que escribes) van en UTF-8, aunque la terminal diga otra cosa.
Encoding.default_external = Encoding::UTF_8

module ClaudeTerminal
  MODELO_POR_DEFECTO = "claude-opus-5-5"

  # Modelos que aceptan el respaldo del servidor (fallbacks: "default"):
  # si el modelo rechaza la petición, la API la reintenta con otro.
  MODELOS_CON_RESPALDO = %w[
    claude-opus-5-5 claude-opus-5 claude-fable-5-2 claude-fable-5-1 claude-sonnet-5-5
  ].freeze
  BETA_RESPALDO = "server-side-fallback-2026-07-01"

  class ErrorDeUso < StandardError; end

  module_function

  # Parámetros extra para el modelo elegido: respaldo solo donde existe.
  def opciones_de_respaldo(modelo)
    return {} unless MODELOS_CON_RESPALDO.include?(modelo)

    { fallbacks: :default, betas: [BETA_RESPALDO] }
  end

  def crear_cliente
    Anthropic::Client.new
  end

  # Texto de la respuesta (solo bloques de texto).
  def texto(mensaje)
    mensaje.content.select { _1.type == :text }.map(&:text).join
  end

  # Explica por qué se detuvo la respuesta, o nil si terminó bien.
  def aviso_de_parada(mensaje)
    case mensaje.stop_reason
    when :refusal
      detalle = mensaje.stop_details&.explanation
      "Claude no respondió a esta petición (rechazo)#{detalle ? ": #{detalle}" : "."}"
    when :max_tokens
      "(La respuesta se cortó: llegó al límite de tokens.)"
    end
  end

  def mensaje_de_error(error)
    case error
    when Anthropic::Errors::APIStatusError
      "Error de la API (#{error.status}#{error.type ? ", #{error.type}" : ""}): #{error.message}"
    when Anthropic::Errors::APIConnectionError
      "No se pudo conectar con la API: #{error.message}"
    else
      "Error: #{error.message}"
    end
  end

  # Conversación en Markdown: solo el texto, sin bloques de razonamiento.
  def a_markdown(modelo, historial, fecha: Time.now)
    partes = ["# Chat con Claude (#{modelo})", "", "_Guardado el #{fecha}_", ""]
    historial.each do |turno|
      partes << (turno[:role] == "user" ? "## Tú" : "## Claude") << ""
      partes << texto_de_turno(turno) << ""
    end
    partes.join("\n")
  end

  def texto_de_turno(turno)
    contenido = turno[:content]
    return contenido if contenido.is_a?(String)

    contenido.select { (_1[:type] || _1["type"]).to_s == "text" }
             .map { _1[:text] || _1["text"] }.join
  end
end
