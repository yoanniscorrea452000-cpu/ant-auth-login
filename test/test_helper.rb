# frozen_string_literal: true

# Las pruebas no usan la red ni una clave real: un servidor HTTP local
# imita la API de Anthropic y guarda cada petición recibida.
require "minitest/autorun"
require "json"
require "socket"
require "stringio"
require_relative "../lib/claude_terminal"

class APIFalsa
  Peticion = Struct.new(:ruta, :cabeceras, :cuerpo)

  attr_reader :peticiones

  # respuestas: lista de hashes de mensaje; cada petición usa la siguiente.
  def initialize(respuestas)
    @respuestas = respuestas.dup
    @peticiones = []
    @servidor = TCPServer.new("127.0.0.1", 0)
    @hilo = Thread.new { atender while true }
  end

  def url = "http://127.0.0.1:#{@servidor.addr[1]}"

  def cliente
    Anthropic::Client.new(api_key: "clave-de-prueba", base_url: url, max_retries: 0)
  end

  def cerrar
    @hilo.kill
    @servidor.close
  end

  private

  def atender
    con = @servidor.accept
    ruta = con.gets.split[1]
    cabeceras = {}
    while (linea = con.gets) && linea != "\r\n"
      k, v = linea.split(":", 2)
      cabeceras[k.downcase] = v.strip
    end
    cuerpo = JSON.parse(con.read(cabeceras["content-length"].to_i))
    @peticiones << Peticion.new(ruta, cabeceras, cuerpo)
    respuesta = @respuestas.shift
    if respuesta[:status]
      enviar(con, respuesta[:status], "application/json", JSON.dump(respuesta[:body]))
    elsif cuerpo["stream"]
      enviar(con, 200, "text/event-stream", sse(respuesta))
    else
      enviar(con, 200, "application/json", JSON.dump(mensaje(respuesta)))
    end
  ensure
    con&.close
  end

  def enviar(con, status, tipo, cuerpo)
    con.write("HTTP/1.1 #{status} X\r\nContent-Type: #{tipo}\r\n" \
              "Content-Length: #{cuerpo.bytesize}\r\nConnection: close\r\n\r\n#{cuerpo}")
  end

  def mensaje(r)
    { id: "msg_1", type: "message", role: "assistant", model: "m",
      content: r[:content], stop_reason: r.fetch(:stop_reason, "end_turn"),
      stop_details: r[:stop_details], stop_sequence: nil,
      usage: { input_tokens: 1, output_tokens: 1 } }
  end

  def sse(r)
    eventos = [["message_start", { type: "message_start",
                                   message: mensaje(r).merge(content: [], stop_reason: nil) }]]
    r[:content].each_with_index do |b, i|
      inicio = b[:type] == "text" ? { type: "text", text: "" } : { type: "thinking", thinking: "", signature: "" }
      eventos << ["content_block_start", { type: "content_block_start", index: i, content_block: inicio }]
      deltas = if b[:type] == "text"
                 b[:text].scan(/.{1,5}/m).map { { type: "text_delta", text: _1 } }
               else
                 [{ type: "thinking_delta", thinking: b[:thinking] },
                  { type: "signature_delta", signature: b[:signature] }]
               end
      deltas.each { eventos << ["content_block_delta", { type: "content_block_delta", index: i, delta: _1 }] }
      eventos << ["content_block_stop", { type: "content_block_stop", index: i }]
    end
    eventos << ["message_delta", { type: "message_delta",
                                   delta: { stop_reason: r.fetch(:stop_reason, "end_turn"),
                                            stop_details: r[:stop_details], stop_sequence: nil },
                                   usage: { output_tokens: 1 } }]
    eventos << ["message_stop", { type: "message_stop" }]
    eventos.map { |e, d| "event: #{e}\ndata: #{JSON.dump(d)}\n\n" }.join
  end
end
