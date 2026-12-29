# frozen_string_literal: true

require "minitest/autorun"
require_relative "incoming_link"

class IncomingLinkTest < Minitest::Test
  def scan(call)
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def charge(price) = price
        def run(cart, amount)
          #{call}
        end
      end
    RUBY
    scan = Chain::IncomingLink.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree)
    scan.build
    proposed, = scan.incoming(scan.graph)
    Chain::IncomingLink.connect_calls(scan.graph, proposed).rows.fetch("p:::Shop#charge(price)")
  end

  def test_all_candidates_are_required
    edges = scan("cart.charge(amount); cart.charge(2)")
    assert_equal ["p:::Shop#run(amount)"], edges.filter_map(&:source)
    assert_equal ["::Integer"], edges.filter_map(&:literal)
    assert edges.all? { _1.requires.include?(:dispatch) }
    assert_equal :no_visible_call, scan("cart.charge(amount); cart.charge(*args)").first.stop
  end
end
