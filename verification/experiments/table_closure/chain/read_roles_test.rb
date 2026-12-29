# frozen_string_literal: true

require "minitest/autorun"
require_relative "read_roles"

class ReadRolesTest < Minitest::Test
  def test_slot_replay_and_occurrences
    scan = Chain::ReadRoles.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def buy
          @item.price
          @item&.size
          sell(item: @item)
          take(@item)
          @item
        end
        def sell(item:); true; end
        def take(item); nil; end
      end
    RUBY
    scan.build
    key = ["::Shop", false, "buy"]
    rows = [[5, [:a, :b], [0, scan.field(key, :@item)], [0, key]]]
    counts = scan.roles(rows, [:a, :b])
    assert_equal({ receiver: 1, safe_receiver: 1, keyword: 1, argument: 1, return: 1 }, counts[:roles])
    assert_equal({ matched: 2 }, counts[:routes])
    assert_equal 2, counts[:identity]
    assert_empty scan.roles(rows, [:a])[:roles]
  end
end
