# frozen_string_literal: true

require "minitest/autorun"
require_relative "write_order"

class WriteOrderTest < Minitest::Test
  def test_entry_and_rhs_reads
    model = WriteOrder.new(<<~RUBY)
      class Shop
        def update
          @a = @a
          @b = unknown
          @b.price
          @c = unknown
        end
        def show
          @a
        end
      end
    RUBY
    assert_equal [false, false], model.reads.fetch("v:::Shop@a")
    counts = Hash.new(0)
    model.audit(counts)
    assert_equal 2, counts[:read_fields]
    assert_equal 1, counts[:adjacent]
  end
end
