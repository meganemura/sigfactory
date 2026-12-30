# frozen_string_literal: true

require "test_helper"

# What `check` keeps of the request for the type of an empty literal, in the
# Shop.
class EmptyLiteralsShopTest < Minitest::Test
  LABEL = <<~RUBY
    class EmptyLabel
      def initialize(order)
        @rows = []
        @order = order
      end

      def tested(order)
        if order.coupon&.percent
          [].max + 1
        end
      end

      def asked(order)
        {}[:a].upcase if order.placed_at?
      end

      def right = @rows.push([].first.to_s)

      def misspelled = [].frist
    end
  RUBY

  def test_a_call_on_the_nil_of_an_empty_literal_keeps_the_request_behind_any_test
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "app/models/empty_label.rb"), LABEL)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal [9, 14, 19], out.scan(/empty_label\.rb:(\d+)/).flatten.map(&:to_i), out + err
      assert_equal 2, out.scan("type annotation").size, out
    end
  end
end
