# frozen_string_literal: true

require "minitest/autorun"
require_relative "converge"

class ConvergeTest < Minitest::Test
  def modules
    { "Shop" => { "class" => true, "objects" => %w[Shop Base], "methods" => {},
                  "itself" => ["<Shop>"], "own" => { "buy" => ["shop.rb", 5, "buy"] } },
      "Base" => { "class" => true, "objects" => ["Base"], "methods" => { "buy" => ["shop.rb", 2, "buy"] },
                  "itself" => ["<Base>"], "own" => {} } }
  end

  def test_shared_body_and_class_receiver
    scan = Chain::Converge.new
    scan.scan(Prism.parse("class Shop; def sell; client.buy(@item); end; end").value)
    result = scan.converge(modules)
    assert_equal 1, result[:shared]
    assert_equal 1, result[:wider]
    assert_equal 0, result[:both_single]
  end

  def test_opaque_override
    data = modules
    data["Shop"]["methods"]["buy"] = [nil, nil, "buy"]
    family = Chain::Converge.family(data, data.keys, "buy")
    assert_equal 1, family[:classes]
    assert_equal 1, family[:incomplete]
  end
end
