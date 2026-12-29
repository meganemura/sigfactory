# frozen_string_literal: true

require "minitest/autorun"
require_relative "declaration_paths"

class DeclarationPathsTest < Minitest::Test
  def test_exact_declaration
    model = { "name" => "::Shop", "associations" => [{ "name" => "items", "model" => "Item" }] }
    token = 'external:[["::Shop::GeneratedAssociationMethods",false,"items"],null]'
    assert_equal :associations, Chain::DeclarationPaths.match(token,:associations,[model])
    assert_nil Chain::DeclarationPaths.match(token,:associations,[model,model])
    model["associations"].first["polymorphic"] = true
    assert_nil Chain::DeclarationPaths.match(token,:associations,[model])
  end

  def test_respect_unrelated_and_later_checks
    requests = [["a",nil,nil,nil,1,%w[first price]],["b",nil,nil,nil,0,["sell"]]]
    run = [nil,nil,nil,nil,nil,{ "m" => requests }]
    paths = Chain::GeneratorPaths.keys(run,{"a" => :attributes},[:attributes],first: true)
    assert_equal ['review:["m",0,0]'], paths["m"].last
    paths = Chain::GeneratorPaths.keys(run,{"a" => :attributes},[:attributes],first: false)
    assert_equal 2, paths["m"].last.size
  end
end
