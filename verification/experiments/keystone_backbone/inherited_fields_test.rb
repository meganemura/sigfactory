# frozen_string_literal: true

require "minitest/autorun"
require_relative "inherited_fields"

class InheritedFieldsTest < Minitest::Test
  def test_superclass_and_include
    m = InheritedFields.new(<<~RUBY)
      module Prices
        def initialize_price
          @price = 1
        end
      end
      class Base
        include Prices
      end
      class Shop < Base
        def show
          @price.round
          @missing.size
          nil
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 2, c[:missing_field]
    assert_equal 1, c[:one_source]
    assert_equal 1, c[[0, :fixed]]
    assert_empty m.sources("v:::Shop@missing")
  end
end
