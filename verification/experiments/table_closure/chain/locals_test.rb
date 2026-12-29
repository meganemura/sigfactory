# frozen_string_literal: true

require "minitest/autorun"
require_relative "locals"

class LocalsTest < Minitest::Test
  def test_only_prior_sibling_assignments
    parsed = Prism.parse(<<~RUBY)
      class Shop
        def name(x)
          a = x
          b = a
          b
        end
        def branch(x)
          a = x if ready
          a
        end
        def rewrite(x)
          a = x
          a = 2
          a
        end
        def dynamic(x)
          a = x
          binding
          a
        end
      end
    RUBY
    assert_empty parsed.errors
    tree = parsed.value
    scan = Chain::Locals.new
    scan.scan(tree)
    graph = scan.build
    table = graph.close(%w[name branch rewrite dynamic].to_h { |n| ["p:::Shop##{n}(x)", "::String"] })
    assert_equal ["m:::Shop#name"], table.keys.grep(/^m:/)
    result = table.fetch("m:::Shop#name")
    assert_equal "::String", result.type
    assert_equal Set["p:::Shop#name(x)"], result.decisions
    assert_includes result.requires, :no_hidden_write
  end
end
