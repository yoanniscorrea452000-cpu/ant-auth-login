# frozen_string_literal: true

require "test_helper"
require_relative "../claude.rb"

class ClaudeRbTest < Minitest::Test
  def setup
    @out = StringIO.new
    @err = StringIO.new
  end

  def teardown = @api&.cerrar

  def correr(argv, respuestas)
    @api = APIFalsa.new(respuestas)
    ClaudeRb.run(argv, cliente: @api.cliente, out: @out, err: @err)
  end

  def test_modelo_por_defecto_con_respaldo
    codigo = correr(["Hola"], [{ content: [{ type: "text", text: "Hola desde la prueba." }] }])
    assert_equal 0, codigo
    assert_equal "Hola desde la prueba.\n", @out.string
    p = @api.peticiones.first
    assert_equal "claude-opus-5-5", p.cuerpo["model"]
    assert_equal 16_000, p.cuerpo["max_tokens"]
    assert_equal "default", p.cuerpo["fallbacks"]
    assert_includes p.cabeceras["anthropic-beta"], "server-side-fallback-2026-07-01"
    assert_equal [{ "role" => "user", "content" => "Hola" }], p.cuerpo["messages"]
  end

  def test_modelo_sin_respaldo
    correr(["-m", "claude-haiku-5-5", "Hola"], [{ content: [{ type: "text", text: "ok" }] }])
    p = @api.peticiones.first
    assert_equal "claude-haiku-5-5", p.cuerpo["model"]
    refute p.cuerpo.key?("fallbacks")
    assert_nil p.cabeceras["anthropic-beta"]
  end

  def test_modelo_desde_variable_de_entorno
    ENV["CLAUDE_MODEL"] = "claude-sonnet-5-5"
    correr(["Hola"], [{ content: [{ type: "text", text: "ok" }] }])
    assert_equal "claude-sonnet-5-5", @api.peticiones.first.cuerpo["model"]
    assert_equal "default", @api.peticiones.first.cuerpo["fallbacks"]
  ensure
    ENV.delete("CLAUDE_MODEL")
  end

  def test_rechazo
    codigo = correr(["x"], [{ content: [], stop_reason: "refusal",
                              stop_details: { type: "refusal", category: nil, explanation: "No puedo." } }])
    assert_equal 1, codigo
    assert_match(/rechazo.*No puedo/, @err.string)
  end

  def test_corte_por_max_tokens
    codigo = correr(["x"], [{ content: [{ type: "text", text: "a medias" }], stop_reason: "max_tokens" }])
    assert_equal 0, codigo
    assert_match(/límite de tokens/, @err.string)
  end

  def test_error_de_la_api
    codigo = correr(["x"], [{ status: 401, body: { type: "error",
                                                  error: { type: "authentication_error", message: "invalid x-api-key" } } }])
    assert_equal 1, codigo
    assert_match(/Error de la API \(401/, @err.string)
  end

  def test_sin_pregunta_y_opcion_desconocida
    assert_equal 1, ClaudeRb.run([], cliente: :no_se_usa, out: @out, err: @err)
    assert_equal 1, ClaudeRb.run(["-z"], cliente: :no_se_usa, out: @out, err: @err)
    assert_equal 1, ClaudeRb.run(["-m"], cliente: :no_se_usa, out: @out, err: @err)
    assert_match(/opción|option/i, @err.string)
  end

  def test_ayuda
    assert_equal 0, ClaudeRb.run(["-h"], out: @out, err: @err)
    assert_match(/-m MODELO/, @out.string)
  end
end
