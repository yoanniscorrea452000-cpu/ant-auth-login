#!/usr/bin/env ruby
# frozen_string_literal: true

# Chat con Claude en la terminal (SDK oficial de Ruby): respuestas en tiempo
# real (streaming) y conversación de varios turnos.
#
# Requisitos: Ruby 3.2+ y `bundle install`.
# Uso:
#   export ANTHROPIC_API_KEY="tu-clave"
#   bundle exec ruby chat.rb
#   bundle exec ruby chat.rb -m claude-sonnet-5-5 -g mi-chat.md
#
# Opciones:
#   -m MODELO    modelo a usar (también: variable CLAUDE_MODEL).
#                Por defecto: claude-opus-5-5.
#   -g ARCHIVO   guarda la conversación en ARCHIVO después de cada respuesta.
#   -h           muestra esta ayuda.
#
# Comandos dentro del chat:
#   /guardar [ARCHIVO]  guarda la conversación ahora
#                       (sin nombre: chat-AAAAMMDD-HHMMSS.md)
#   /nuevo              empieza una conversación nueva
#   /salir              termina (también Ctrl+D)

require_relative "lib/claude_terminal"

class Chat
  attr_reader :historial

  def self.ayuda
    File.readlines(__FILE__).drop(3).take_while { _1.start_with?("#") }
        .map { _1.sub(/^# ?/, "") }.join
  end

  def initialize(cliente:, modelo:, autoguardado: nil, entrada: $stdin, out: $stdout, err: $stderr)
    @cliente = cliente
    @modelo = modelo
    @autoguardado = autoguardado
    @entrada = entrada
    @out = out
    @err = err
    @historial = []
  end

  def run
    @out.puts "Chat con #{@modelo}. Escribe /salir para terminar."
    loop do
      @out.print "\nTú: "
      linea = @entrada.gets
      break if linea.nil? # Ctrl+D

      linea = linea.strip
      next if linea.empty?

      case linea
      when "/salir" then break
      when "/nuevo"
        @historial.clear
        @out.puts "(Conversación nueva.)"
      when %r{\A/guardar(?:\s+(.+))?\z}
        guardar(Regexp.last_match(1) || "chat-#{Time.now.strftime('%Y%m%d-%H%M%S')}.md", avisar: true)
      else
        turno(linea)
      end
    end
    @out.puts
    0
  end

  # Un turno: envía el historial, muestra la respuesta mientras llega y
  # guarda el contenido completo (incluidos los bloques de razonamiento,
  # que deben volver sin cambios en el siguiente turno).
  def turno(texto)
    @historial << { role: "user", content: texto }
    @out.print "\nClaude: "
    stream = @cliente.beta.messages.stream(
      model: @modelo,
      max_tokens: 64_000,
      messages: @historial,
      **ClaudeTerminal.opciones_de_respaldo(@modelo)
    )
    stream.text.each { @out.print(_1); @out.flush }
    mensaje = stream.accumulated_message
    @out.puts

    if mensaje.stop_reason == :refusal
      @historial.pop
      @err.puts ClaudeTerminal.aviso_de_parada(mensaje)
      return
    end
    aviso = ClaudeTerminal.aviso_de_parada(mensaje)
    @err.puts aviso if aviso

    @historial << { role: "assistant", content: mensaje.content.map(&:deep_to_h) }
    guardar(@autoguardado) if @autoguardado
  rescue Anthropic::Errors::Error => e
    @historial.pop
    @out.puts
    @err.puts ClaudeTerminal.mensaje_de_error(e)
  rescue Interrupt
    @historial.pop
    @out.puts "\n(Respuesta interrumpida.)"
  end

  def guardar(archivo, avisar: false)
    if @historial.empty?
      @out.puts "(Todavía no hay nada que guardar.)" if avisar
      return
    end
    File.write(archivo, ClaudeTerminal.a_markdown(@modelo, @historial))
    @out.puts "(Conversación guardada en #{archivo}.)" if avisar
  rescue SystemCallError
    @err.puts "No se pudo guardar en #{archivo}."
  end
end

if $PROGRAM_NAME == __FILE__
  modelo = ENV.fetch("CLAUDE_MODEL", ClaudeTerminal::MODELO_POR_DEFECTO)
  autoguardado = nil
  begin
    OptionParser.new do |o|
      o.on("-m MODELO") { modelo = _1 }
      o.on("-g ARCHIVO") { autoguardado = _1 }
      o.on("-h") { print Chat.ayuda; exit 0 }
    end.parse!(ARGV)
    cliente = ClaudeTerminal.crear_cliente
  rescue OptionParser::ParseError => e
    warn "Error: #{e.message} (usa -h para ver la ayuda)."
    exit 1
  rescue Anthropic::Errors::Error, ArgumentError => e
    warn ClaudeTerminal.mensaje_de_error(e)
    exit 1
  end
  exit Chat.new(cliente:, modelo:, autoguardado:).run
end
