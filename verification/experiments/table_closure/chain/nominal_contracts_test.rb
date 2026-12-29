# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_contracts"

class NominalContractsTest < Minitest::Test
  def choose(*types)
    Chain::FixedContracts.allocate.select(types.map { |t| RBS::Parser.parse_method_type(t) },1)
  end

  def test_union_and_unknown
    overloads = ["(::String) -> ::Integer","(::Integer) -> ::String"].map { |t| RBS::Parser.parse_method_type(t) }
    assert_equal Set["::String"],Chain::FixedContracts.allocate.select(overloads,1,["::Integer"]).first
    assert_equal Set["::Integer"],choose("() -> ::String","(::String) -> ::Integer").first
    assert_equal Set["::String","::Integer"],choose("(::Integer) -> ::String","(::String) -> ::Integer").first
    assert_nil choose("(untyped) -> ::Integer")
    assert_nil choose("(::Integer) -> untyped","(::String) -> ::Integer")
    assert_nil choose("() -> ::String")
  end

  def test_native_only
    methods = {"size"=>0}
    table = {"modules"=>{"String"=>{"objects"=>["String"],"methods"=>methods}},"constants"=>[]}
    scan = Chain::NominalContracts.new(table,Set.new)
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    call = Prism.parse('"item".size').value.statements.body.first
    key = ["::Shop",false,"run"]
    assert_equal Set["::Integer"],scan.contract(call,key,core).first
    methods["size"] = ["shop.rb",1,"size"]
    assert_nil scan.contract(call,key,core)
  end
end
