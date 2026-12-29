# frozen_string_literal: true

require "minitest/autorun"
require_relative "readers"

class ReadersTest < Minitest::Test
  def test_count_inherited_body_once
    scan = Chain::Readers.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def prepare; @item = source; end
        def buy; @item || @item; end
      end
    RUBY
    modules = %w[Market Outlet].to_h do |name|
      [name, { "class" => true, "objects" => [name, "Shop"], "methods" => {} }]
    end
    modules["Shop"] = { "class" => true, "objects" => ["Shop"],
                        "methods" => { "buy" => ["/app/shop.rb", 3, "buy"] } }
    stats = scan.survey_reads(modules, {})
    assert_equal 0, stats[:lexical][:shared]
    assert_equal 4, stats[:contextual][:shared_reads]
    assert_equal 2, stats[:contextual][:distinct]
    assert_equal 2, stats[:contextual][:same_owner]
  end
end
