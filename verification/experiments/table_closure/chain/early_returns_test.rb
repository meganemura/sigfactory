# frozen_string_literal: true

require "minitest/autorun"
require_relative "early_returns"

class EarlyReturnsTest < Minitest::Test
  class Shop < Chain::EarlyArguments
    def initialize
      super({"constants"=>[],"modules"=>{}},Set.new)
      @iterating = true
      @proofs = @premises = {}
      @written = Set.new
    end

    def result(code)
      key = ["::Shop",false,"size"]
      @facts = {parameter_id(key,:x)=>Set["nil","::String"]}
      d = Prism.parse("def size(x); #{code}; end").value.statements.body.first
      @written = ResponseRoute.nodes(d).grep(Prism::LocalVariableWriteNode).map(&:name).to_set
      exits(d,key)
    end

    def dispatch(type,call)
      throw :unknown unless type == "::String" && call.name == :length
      Set["::Integer"]
    end
  end

  def test_return_and_fallthrough
    shop = Shop.new
    assert_equal Set["::Integer"],shop.result("return 0 unless x; x.length")
    assert_equal Set["::Integer","nil"],shop.result("a = x; return unless a; a.length")
    assert_nil shop.result("x.length")
  end

  def test_not_dominating
    assert_nil Shop.new.result("if other; return unless x; end; x.length")
    assert_nil Shop.new.result("return unless x; x = nil; x.length")
    assert_nil Shop.new.result("return unless other; x.length")
    assert_nil Shop.new.result("return unless x; binding; x.length")
  end
end
