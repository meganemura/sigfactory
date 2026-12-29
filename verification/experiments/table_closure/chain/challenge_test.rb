# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "challenge"

class ChallengeTest < Minitest::Test
  def test_callback_and_template
    tree = Prism.parse(<<~RUBY).value
      class Base
        def prepare; @item = source; end
      end
      class Shop < Base
        def sell; Order.new(@item); end
        validate { Order.new(other) }
      end
      class Market < Base
        def sell; Order.new(@item); end
      end
      class Order
        def initialize(item); @item = item; end
      end
    RUBY
    scan = Chain::Challenge.new
    scan.scan(tree)
    scan.build
    modules = %w[Shop Market Order].to_h { [_1, { "objects" => [_1, "Base"] }] }
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      Dir.mkdir("#{root}/app/views")
      File.write("#{root}/app/views/shop.erb", "<%= Order.new(sale) %>")
      result = scan.challenge(tree, root, modules, []).first
      assert_equal 2, result[:targets]
      assert_equal 1, result[:unmatched]
      assert_equal 1, result[:view_hits]
      assert_equal 1, result[:union]
      assert_equal 0, result[:retained]
    end
  end
end
