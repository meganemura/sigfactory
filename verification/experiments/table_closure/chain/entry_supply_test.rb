# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_supply"

class EntrySupplyTest < Minitest::Test
  def test_distinguish_actual_from_default_and_unbound
    scan = Chain::EntrySupply.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def order(x: nil); end
        def run
          order(x: params[:cart])
          order(x: 1)
          order
          order(**options)
          other.order(x: value)
        end
      end
    RUBY
    assert_equal Set[:boundary,:literal,:default,:shape], scan.index.fetch("p:::Shop#order(x)")
  end
end
