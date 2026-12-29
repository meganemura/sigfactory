# frozen_string_literal: true

require "minitest/autorun"
require_relative "constant_gems"

class ConstantGemsTest < Minitest::Test
  def evidence(result)
    reader = Object.new
    reader.define_singleton_method(:inspect_token) do |token|
      raise unless JSON.parse(token.delete_prefix("external:")).first == ["::Shop",true,"build"]
      result
    end
    modules = { "Shop" => { "itself" => ["<Shop>"], "own" => { "build" => ["/gems/shop.rb",1,"build"] } } }
    call = Prism.parse("::Shop.build.price").value.statements.body.first
    Chain::ConstantGems.evidence(call,modules,reader)
  end

  def test_first_call_evidence
    assert_equal :signature, evidence([:concrete,:send])
    assert_equal :send, evidence([:no_match,:send])
    assert_equal :unavailable, evidence(nil)
  end
end
