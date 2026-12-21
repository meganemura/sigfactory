# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_local"

class PredicateLocalTest < Minitest::Test
  def test_same_header_only
    source = <<~RUBY
      class C
        def check
          return if ready?
        end
        def ready? = field && external && missing && repeated && ambiguous && fallback
        def field = @field
        def ambiguous = nil
        def ambiguous = false
        private def fallback = @x || super
        def self.missing = true
      end
      class C
        def external = true
        def repeated = false
      end
      class Other
        def repeated = false
      end
    RUBY
    assert_equal({instance_variable_read_node: 1, one_elsewhere: 1, no_def_name: 1,
                  multiple_elsewhere: 1, ambiguous: 1, fallback: 1}, PredicateLocal.count([source]))
  end
end
