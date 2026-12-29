# frozen_string_literal: true

require "minitest/autorun"
require_relative "access_demand"

class AccessDemandTest < Minitest::Test
  def test_minimum_preserves_full_mask
    assert_equal 2, Chain::AccessDemand.minimum([3, 6, 7, 3], 7, 2)
    assert_equal 1, Chain::AccessDemand.minimum([3, 6, 2], 7, 2)
    assert_equal 0, Chain::AccessDemand.minimum([3, 6], 2, 2)
  end

  def audit(**options)
    scan = Chain::AccessDemand.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        attr_accessor :item
        def clear; self.item = nil; end
        def show; !item || item.price; end
      end
    RUBY
    scan.audit({ "NilClass" => { "class" => true, "objects" => ["NilClass"], "methods" => { "!" => {} } } }, **options)
  end

  def test_missing_writes_and_guarded_reads
    assert_equal 1, audit[:new_conflict]
    assert_equal 0, audit(open_writers: true)[:new_conflict]
    assert_equal 0, audit(allow_nil: true)[:new_conflict]
  end
end
