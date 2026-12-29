# frozen_string_literal: true

require "minitest/autorun"
require_relative "backflow"

class BackflowTest < Minitest::Test
  def test_do_not_count_same_origin_twice
    g = Chain::Graph.new
    g.add(:out, :return, source: :left)
    g.add(:out, :return, source: :right)
    g.add(:left, :pass, source: :in)
    g.add(:right, :pass, source: :in)
    g.add(:in, :pass, source: :left)
    paths = Chain::Backflow.new(g, {out: "bool"}).paths
    assert_equal({out: [2, :pass]}, paths[:in])
  end

  def test_two_interfaces_in_alternative_branches
    scan = Chain::Trade.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def dispatch(x) = case mode; when 1 then left(x); when 2 then right(x); end
        def left(x) = x.price
        def right(x) = x.name
      end
    RUBY
    scan.build
    ref = { "p:::Shop#left(x)" => [:interface, nil, "_Price"],
            "p:::Shop#right(x)" => [:interface, nil, "_Name"],
            "p:::Shop#dispatch(x)" => [:untyped] }
    assert_equal({["p", :untyped, 2, [:case_arm]] => 1},
                 Chain::Backflow.intersections(scan, scan.graph, {}, ref))
  end
end
