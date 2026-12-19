# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require_relative "../chat.rb"

class ChatTest < Minitest::Test
  PENSAMIENTO = { type: "thinking", thinking: "", signature: "firma1" }.freeze

  def setup
    @out = StringIO.new
    @err = StringIO.new
    @dir = Dir.mktmpdir
  end

  def teardown
    @api&.cerrar
    FileUtils.rm_rf(@dir)
  end

  def chat(entrada, respuestas, modelo: "claude-opus-5-5", autoguardado: nil)
    @api = APIFalsa.new(respuestas)
    c = Chat.new(cliente: @api.cliente, modelo:, autoguardado:,
                 entrada: StringIO.new(entrada), out: @out, err: @err)
    c.run
    c
  end

  def test_dos_turnos_conservan_el_razonamiento
    c = chat("Hola\n¿Y tú?\n/salir\n", [
      { content: [PENSAMIENTO, { type: "text", text: "¡Hola! ¿Qué tal?" }] },
      { content: [{ type: "text", text: "Bien, gracias." }] }
    ])
    assert_includes @out.string, "¡Hola! ¿Qué tal?"
    assert_includes @out.string, "Bien, gracias."

    segunda = @api.peticiones[1].cuerpo
    assert_equal true, segunda["stream"]
    assert_equal 64_000, segunda["max_tokens"]
    assert_equal "default", segunda["fallbacks"]
    assert_equal %w[user assistant user], segunda["messages"].map { _1["role"] }
    asistente = segunda["messages"][1]["content"]
    assert_equal({ "type" => "thinking", "thinking" => "", "signature" => "firma1" }, asistente[0])
    assert_equal "¡Hola! ¿Qué tal?", asistente[1]["text"]
    assert_equal 4, c.historial.size
  end

  def test_modelo_sin_respaldo
    chat("Hola\n", [{ content: [{ type: "text", text: "ok" }] }], modelo: "claude-haiku-5-5")
    refute @api.peticiones.first.cuerpo.key?("fallbacks")
  end

  def test_guardar_y_autoguardado_dan_el_mismo_archivo
    manual = File.join(@dir, "copia.md")
    auto = File.join(@dir, "auto.md")
    chat("Hola\n/guardar #{manual}\n", [{ content: [PENSAMIENTO, { type: "text", text: "Hola." }] }],
         autoguardado: auto)
    md = File.read(manual)
    assert_match(/\A# Chat con Claude \(claude-opus-5-5\)/, md)
    assert_match(/## Tú\n\nHola\n\n## Claude\n\nHola\.\n/, md)
    assert_equal md.sub(/_Guardado.*_/, ""), File.read(auto).sub(/_Guardado.*_/, "")
    assert_includes @out.string, "(Conversación guardada en #{manual}.)"
  end

  def test_guardar_sin_conversacion
    chat("/guardar\n", [])
    assert_includes @out.string, "(Todavía no hay nada que guardar.)"
  end

  def test_guardar_en_carpeta_inexistente
    chat("Hola\n/guardar #{@dir}/no/existe.md\n", [{ content: [{ type: "text", text: "ok" }] }])
    assert_includes @err.string, "No se pudo guardar en #{@dir}/no/existe.md."
  end

  def test_nuevo_borra_el_historial
    c = chat("Hola\n/nuevo\nOtra\n", [{ content: [{ type: "text", text: "a" }] },
                                       { content: [{ type: "text", text: "b" }] }])
    assert_equal 1, @api.peticiones[1].cuerpo["messages"].size
    assert_equal 2, c.historial.size
  end

  def test_rechazo_y_error_quitan_el_turno
    c = chat("uno\ndos\ntres\n", [
      { content: [], stop_reason: "refusal", stop_details: { type: "refusal", category: nil, explanation: nil } },
      { status: 529, body: { type: "error", error: { type: "overloaded_error", message: "Overloaded" } } },
      { content: [{ type: "text", text: "ok" }] }
    ])
    assert_match(/rechazo/, @err.string)
    assert_match(/Error de la API \(529/, @err.string)
    assert_equal [{ "role" => "user", "content" => "tres" }], @api.peticiones[2].cuerpo["messages"]
    assert_equal 2, c.historial.size
  end
end
