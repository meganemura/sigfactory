# frozen_string_literal: true

require "minitest/autorun"
require_relative "consumers"

class ConsumersTest < Minitest::Test
  def test_each_gate_and_joint_branches
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label(x) = x.pluck(:label).join
        def names(x) = x.map(&:name).join
        def both(x) = ready ? x.pluck(:label).join : x.map(&:name).join
        def unknown(x) = x.scan(/a/) { log }.join
        def safe(x) = x&.compact_blank.join
      end
    RUBY
    scan = Chain::Consumers.new.initialize_mode([:branch, :short_circuit, :join] + Chain::Consumers::GATES)
    scan.scan(tree)
    scan.build
    result = scan.close({})
    costs = scan.replay(result)
    assert_equal 64, costs.size
    assert_equal 0, costs.fetch([:join])
    assert_equal 1, costs.fetch([:pluck, :join])
    assert_equal 3, costs.fetch([:map, :pluck, :join])
    refute result.key?("m:::Shop#unknown")
    refute result.key?("m:::Shop#safe")
  end
end
