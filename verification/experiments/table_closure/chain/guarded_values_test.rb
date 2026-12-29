# frozen_string_literal: true

require "minitest/autorun"
require_relative "guarded_values"

class GuardedValuesTest < Minitest::Test
  class Shop < Chain::GuardedArguments
    def initialize
      super({"constants"=>[],"modules"=>{"String"=>{"class"=>true}}},Set.new)
      @iterating = true
      @key = ["::Shop",false,"cost"]
      @locals = {}
      @written = Set.new
      @needs = Set.new
      @proofs = @premises = {}
      @facts = {parameter_id(@key,:x)=>Set["nil","::String"]}
    end

    def run_expr(code)
      catch(:unknown) { evaluate(Prism.parse(code,scopes: [[:x,:y]]).value.statements.body.first) }
    end

    def dispatch(type,call)
      throw :unknown unless type == "::String" && call.name == :length
      Set["::Integer"]
    end
  end

  def test_guarded_read
    scan = Shop.new
    assert_equal Set["nil","::Integer"],scan.run_expr("x && x.length")
    assert_nil scan.run_expr("x.length")
    assert_nil scan.run_expr("x && y.length")
    assert_nil scan.run_expr("x || x.length")
  end

  def test_fallback
    scan = Shop.new
    assert_equal Set["::String"],scan.run_expr('x || ""')
    assert_equal Set["false"],scan.run_expr("false && y")
    assert_nil scan.run_expr("x || y")
  end
end
