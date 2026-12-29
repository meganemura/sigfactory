# frozen_string_literal: true

require "minitest/autorun"
require_relative "indirect_entries"

class IndirectEntriesTest < Minitest::Test
  def test_reference_roles
    tree = Prism.parse(<<~RUBY).value
      method(:sell)
      public_send("buy", :coin)
      items.map(&:price)
      after_save :refresh
      rescue_from Error, with: :recover
      cache.fetch(:sell)
      send(name)
    RUBY
    refs = Chain::IndirectEntries.references(tree)
    assert_equal Set[:reference,:symbol], refs["sell"]
    assert_equal Set[:dynamic], refs["buy"]
    assert_equal Set[:block], refs["price"]
    assert_equal Set[:callback], refs["refresh"]
    assert_equal Set[:callback], refs["recover"]
    assert_equal Set[:symbol], refs["coin"]
    refute refs.key?("name")
  end
end
