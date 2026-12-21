# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_input"

class FormatInputTest < Minitest::Test
  def test_symbol_keyed_literal
    ["render json: {a: 1}", "render status: :ok, json: {a: value}"].each do |text|
      n = FormatOutput.parse(text)
      assert FormatInput.literal?(n, FormatScarp::RULE.place(n))
      refute FormatInput.literal?(n, [0, 0, 0, 0])
    end
    ["render json: data", "render json: {**data}", "render json: {key => 1}",
     "render json: {}, **opts", "render json: {}, callback: cb", "other.render json: {}",
     "render({json: {}})"].each do |text|
      n = FormatOutput.parse(text)
      refute FormatInput.literal?(n, FormatScarp::RULE.place(n)), text
    end
  end

  def test_missing_evidence
    assert_raises(RuntimeError) { FormatInput.check({x: []}, {}) }
    assert_equal({"drift" => 1}, FormatInput.check({x: [nil, {"calls" => []}, {[] => :json_hash}, "render"]},
                                                  {x: [nil, {"calls" => []}, {}, :string_candidate]}))
  end
end
