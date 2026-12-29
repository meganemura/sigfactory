# frozen_string_literal: true

require "minitest/autorun"
require_relative "cache_writers"

class CacheWritersTest < Minitest::Test
  def check(body,id = "m:::Shop#sell")
    scan = Chain::CacheWriters.new
    scan.visit(Prism.parse(<<~RUBY).value)
      module ActiveModel::Validations
        def errors; @errors ||= Errors.new(self); end
      end
      class Shop
        def reset; #{body}; end
      end
    RUBY
    scan.classify(id,:@errors,{"Shop" => {"objects" => %w[Shop ActiveModel::Validations]}})
  end

  def test_cache_paths
    assert_equal :allocation_or_reset,check("@errors = nil")
    assert_equal :other,check("@errors = other")
    assert_equal :reflective,check("instance_variable_set(name, other)")
    assert_equal :allocation_or_reset,check("instance_variable_set(:@other, nil)")
    assert_equal :caller_needed,check("nil","p:::Shop#sell(x)")
  end
end
