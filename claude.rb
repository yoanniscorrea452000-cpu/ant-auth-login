#!/usr/bin/env ruby
# frozen_string_literal: true

# Hazle una pregunta a Claude desde la terminal (SDK oficial de Ruby).
#
# Requisitos: Ruby 3.2+ y `bundle install`.
# Uso:
#   export ANTHROPIC_API_KEY="tu-clave"
#   bundle exec ruby claude.rb "¿Cuál es la capital de Francia?"
#   bundle exec ruby claude.rb -m claude-sonnet-5-5 "Explica qué es Liquid"
#
# Opciones:
#   -m MODELO    modelo a usar (también: variable CLAUDE_MODEL).
#                Por defecto: claude-opus-5-5.
#   -h           muestra esta ayuda.

require_relative "lib/claude_terminal"

module ClaudeRb
  module_function

  def ayuda
    File.readlines(__FILE__).drop(3).take_while { _1.start_with?("#") }
        .map { _1.sub(/^# ?/, "") }.join
  end

  # Devuelve el código de salida.
  def run(argv, cliente: nil, out: $stdout, err: $stderr)
    modelo = ENV.fetch("CLAUDE_MODEL", ClaudeTerminal::MODELO_POR_DEFECTO)
    OptionParser.new do |o|
      o.on("-m MODELO") { modelo = _1 }
      o.on("-h") { out.print(ayuda); return 0 }
    end.parse!(argv)

    pregunta = argv.join(" ").strip
    if pregunta.empty?
      err.puts "Uso: ruby claude.rb [-m MODELO] \"tu pregunta\" (usa -h para ver la ayuda)."
      return 1
    end

    cliente ||= ClaudeTerminal.crear_cliente
    mensaje = cliente.beta.messages.create(
      model: modelo,
      max_tokens: 16_000,
      messages: [{ role: "user", content: pregunta }],
      **ClaudeTerminal.opciones_de_respaldo(modelo)
    )

    aviso = ClaudeTerminal.aviso_de_parada(mensaje)
    if mensaje.stop_reason == :refusal
      err.puts aviso
      return 1
    end
    out.puts ClaudeTerminal.texto(mensaje)
    err.puts aviso if aviso
    0
  rescue OptionParser::ParseError => e
    err.puts "Error: #{e.message} (usa -h para ver la ayuda)."
    1
  rescue Anthropic::Errors::Error, ArgumentError => e
    err.puts ClaudeTerminal.mensaje_de_error(e)
    1
  end
end

exit ClaudeRb.run(ARGV.dup) if $PROGRAM_NAME == __FILE__
