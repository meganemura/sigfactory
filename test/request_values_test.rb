# frozen_string_literal: true

require_relative "test_helper"

class RequestValuesTest < Minitest::Test
  V = Sigfactory::RequestValues

  # What the calls of a text hand on, as `name 0:key`, with a dot for a
  # value under a key of another.
  def handed(text)
    V.of(text).flat_map do |(line, name), row|
      (row.places.to_a + row.keywords.to_a).map { |at, value| "#{line} #{name} #{at}:#{value.key}#{"." if value.inner}" }
    end.sort
  end

  def test_a_read_of_the_parameters_that_a_call_hands_on_is_found
    assert_equal ["1 redeem 0:token"], handed("Token.redeem(params[:token])")
    assert_equal ["1 redeem 0:token"], handed("Token.redeem(params[\"token\"].presence)")
    assert_equal ["1 redeem 0:token."], handed("Token.redeem(params[:token][:code])")
    assert_equal ["1 redeem 0:token."], handed("Token.redeem(params[:token].presence[:code].presence)")
    assert_equal ["1 redeem 1:a", "1 redeem by:b"], handed("Token.redeem(1, params[:a], by: params[:b])")
    assert_equal ["2 redeem 0:token"], handed("Token.\n  redeem(params[:token])").map { _1.sub(/\A1/, "2") }
  end

  def test_no_other_value_is
    ["Token.redeem(token)", "Token.redeem(order[:token])", "Token.redeem(self.params[:token])", "Token.redeem(params(1)[:token])", "Token.redeem(params[key])",
     "Token.redeem(params[:token].to_s)", "Token.redeem(params[:token][0])", "Token.redeem(params[:token][\"code\"])", "Token.redeem(params&.[](:token))", "Token.redeem(params[:token] || 1)",
     "Token.redeem(*params[:token])", "Token.redeem(*rest, params[:token])", "Token.redeem(params[:token, 1])", "Token.redeem(params[1])", "Token.redeem(by: params[:b], **more)",
     "Token.redeem(by: params[:b], key => 1)", "Token.redeem(by: params[:b], by: 1)", "Token.redeem(params[:token].presence { 1 })", "Token.redeem(params { 1 }[:token])"].each do |text|
      assert_empty handed(text), text
    end
  end

  # Two calls of one name on a line are one row for the checker.
  def test_calls_of_one_name_on_a_line_must_agree
    assert_empty handed("a.take(params[:x]); b.take(params[:y])").grep(/take/)
    assert_equal ["1 take 0:x"], handed("a.take(params[:x], 1); b.take(params[:x], params[:y])").grep(/take/)
  end

  def call(arguments, keywords = {})
    Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "redeem", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: arguments, keywords: keywords, spread: false)
  end

  def test_only_what_has_no_type_takes_one
    row = V.of("Token.redeem(params[:a], params[:b], by: params[:c])").fetch([1, "redeem"])
    typed = V.typed(call([%w[send untyped], %w[send ::String]], { "by" => "untyped" }), row) { true }
    assert_equal [["send", V::TYPE], %w[send ::String]], typed.arguments
    assert_equal({ "by" => V::TYPE }, typed.keywords)
    kept = V.typed(call([%w[send untyped], %w[send untyped]], { "by" => "untyped" }), row) { _1.key == "b" }
    assert_equal ["untyped", V::TYPE], kept.arguments.map(&:last)
    assert_equal({ "by" => "untyped" }, kept.keywords)
  end

  def test_a_type_that_came_from_a_request_is_known
    assert V.holds?(V::TYPE)
    assert V.holds?((V::TYPES.reverse + ["::Symbol"]).join(" | "))
    refute V.holds?("::String | nil")
    refute V.holds?(nil)
  end

  def opened(text) = V.opened({ "a.rb" => text }).map { !_1.nil? }

  def test_code_that_changes_the_query_or_the_body_closes_every_key
    ["request.query_parameters[:a] = 1", "request.query_parameters.merge!(a: 1)", "request.request_parameters = given", "request.GET.store(\"a\", 1)", "keep(request.POST)",
     "form = request.request_parameters", "ActionDispatch::Request.parameter_parsers = own", "ActionDispatch::Request.parameter_parsers[:xml] = own", "config.active_support.parse_json_times = true",
     "ActiveSupport.parse_json_times ||= true", "env[\"rack.request.form_hash\"] = given", "env[\"action_dispatch.request.request_parameters\"] = given", "def query_parameters = given", "def POST = given",
     "request.send(:request_parameters=, given)", "request.stubs(query_parameters: given)", "allow(request).to receive(:query_parameters)", "request.query_parameters.each { |key, value| value }",
     "class Own\n  def call(env)\n    keep(request.query_parameters)\n  end\nend", "class ParcelsController < ApplicationController\n  def process_action(*) = keep(request.query_parameters)\nend",
     "class ParcelsController < Own::Metal\n  def show = keep(request.query_parameters)\nend"].each do |text|
      assert_equal [true, true], opened(text), text
    end
  end

  # Rails has joined them by the time an action runs, so a later write
  # reaches only a hash that both hold.
  def test_what_a_controller_does_with_them_reaches_what_is_under_a_key
    ["def show = keep(request.query_parameters)", "def show = request.query_parameters[:a] = 1", "def show = request.request_parameters.merge!(a: 1)"].each do |text|
      assert_equal [false, true], opened("class ParcelsController < ApplicationController\n  #{text}\nend"), text
    end
    assert_equal [false, true], opened("request.query_parameters[:entry]")
    assert_equal [false, true], opened("event.payload[:request].query_parameters.merge(event.payload[:request].request_parameters)")
  end

  def test_what_only_reads_them_closes_none
    ["request.query_parameters.key?(:a)", "request.query_parameters.to_query", "keep(query_parameters: 1)", "{ request_parameters: 1 }", "params[:query]", "total = 1"].each do |text|
      assert_equal [false, false], opened(text), text
    end
  end

  # RequestWrites gives one place for all the keys it is asked about.
  def test_only_the_keys_that_a_text_writes_are_closed
    asked = 0
    places = ->(written) { ->(keys) { (asked += 1) && keys.intersect?(written) ? keys.to_h { [_1, "a.rb:1"] } : {} } }
    keys = %w[a b c d e f g].to_set
    assert_equal({ "c" => "a.rb:1", "f" => "a.rb:1" }, V.closed(keys, &places.(Set["c", "f"])))
    assert_empty V.closed(keys, &places.(Set[]))
    asked = 0
    assert_equal keys, V.closed(keys, &places.(keys | [V::NONE])).keys.to_set
    assert_equal 2, asked
  end
end
