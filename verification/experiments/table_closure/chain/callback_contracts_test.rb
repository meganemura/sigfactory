# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_contracts"

class CallbackContractsTest < Minitest::Test
  def check(*signatures)
    types = signatures.map { |s| RBS::Parser.parse_method_type(s) }
    Chain::FixedContracts.allocate.independent_callback(types,[],"::Shop")
  end

  def test_all_overloads
    stable = "() { (::Integer) -> void } -> self"
    other = "() { () -> top } -> ::String"
    assert_equal Set["::Shop","::String"],check(stable,other).first
    assert_nil check(stable,"[X] () { () -> X } -> X")
    assert_equal Set["::Integer"],check("[X] () { () -> X } -> ::Integer").first
    assert_nil check("[X] () { (X) -> X } -> ::Integer")
    assert_nil check(stable,"() { () -> bool } -> ::Integer")
    assert_nil check(stable,"() { () -> void } -> untyped")
  end

  def test_escape
    scan = Chain::CallbackContracts.new({"modules"=>{"Shop"=>{"objects"=>["Shop"],"methods"=>{"visit"=>0}}},"constants"=>[]},Set.new)
    pins = Object.new
    def pins.callback(*) = [Set["::Shop"],[["Shop",false,"visit","() { () -> void } -> self"]]]
    scan.instance_variable_set(:@pins,pins)
    scan.instance_variable_set(:@events,{nil=>[]})
    scan.instance_variable_set(:@needs,Set.new)
    scan.instance_variable_set(:@used,Set.new)
    run = lambda do |source|
      node = Prism.parse(source).value.statements.body.first
      catch(:stop) { scan.invoke("Shop",false,node,0) }
    end
    assert_equal ["::Shop"],run.call("visit { 2 }")
    assert_equal :escape,run.call("visit { break 3 }")
    assert_equal :argument,run.call("visit(*args) { 1 }")
  end
end
