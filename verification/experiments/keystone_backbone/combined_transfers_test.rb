# frozen_string_literal: true

require "minitest/autorun"
require_relative "combined_transfers"

class CombinedTransfersTest < Minitest::Test
  def test_joint_only_and_nested_cache
    m = CombinedTransfers.new(<<~RUBY)
      class Shop < ApplicationRecord
        def lookup
          flag ? Shop.find(id) : items.map(&:name)
        end
        def products
          @products ||= items.map(&:name)
        end
        def show
          products.size
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 1, c[[:nested, :new]]
    assert_equal 1, c[[%i[finder collection], :exclusive]]
    assert_equal 0, c[[CombinedTransfers::RULES, :exclusive]]
  end
end
