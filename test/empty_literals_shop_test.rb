# frozen_string_literal: true

require "test_helper"

# What `check` leaves of the request for the type of an empty literal, in the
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

      def right
        [].max.to_d + 1
      end

      def misspelled = [].frist
    end
  RUBY

  def test_a_call_on_the_nil_of_an_empty_literal_is_said_behind_any_test
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "app/models/empty_label.rb"), LABEL)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal [9, 14, 21], out.scan(/empty_label\.rb:(\d+)/).flatten.map(&:to_i), out + err
      assert_includes out, "This array is empty, so `max` gives nil. nil has no method `+`."
      assert_includes out, "This hash is empty, so `[]` gives nil. nil has no method `upcase`."
      refute_includes out, "type annotation"
    end
  end
end
