# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_stores"

class EntryStoresTest < Minitest::Test
  def test_only_direct_instance_stores_in_selected_signatures
    scan = Chain::EntryStores.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def total(price, tax)
          @price = price
          @tax = tax.round
        end
        def other(price)
          @other = price
        end
      end
    RUBY
    key = ["::Shop",false,"total"]
    ids = %i[price tax].map { |name| scan.parameter_id(key,name) }
    assert_equal({ids.first => Set[scan.field(key,:@price)]},scan.stores(ids.to_set))
    assert_equal [scan.method_id(key)],ids.map { |id| Chain::SignatureFloor.method_key(id) }.uniq
  end
end
