# frozen_string_literal: true

require "test_helper"

# A sum with a length of time, and a time beside one of another class or in a
# column, in the booted shop: the check says nothing of one that runs, and
# refuses the others.
class DurationSumsShopTest < Minitest::Test
  RUNS = <<~SRC
    class Span
      def left = Time.now - 5.minutes
      def right = 60 * 5.minutes
      def day = Date.today + 1.hour
      def days = (Time.now - Time.at(0)) / 1.day
      def later
        at = Time.now
        at += 1.hour
        at -= 30.seconds
        at
      end
      def long? = 5.minutes < 600
      def soon = 5.minutes.from_now
      def gone = Time.now - Time.current
      def gone_dated = Time.now - Time.now.to_datetime
      def past? = Time.now < Time.current
      def past_dated? = Time.now >= Time.now.to_datetime
      def few? = 5 < 5.minutes
      def many? = 5.0 >= 5.minutes
      def exact? = BigDecimal("1") <= 5.minutes
      def late? = (Time.now - Time.at(0)) > 5.minutes
      def orders = Order.where(placed_at: Date.today..Date.today)
      def ordered = Order.new(placed_at: Date.today, note: "a")
      def ordered_at = Order.new(placed_at: Time.now.to_datetime)
    end
  SRC
  RAISES = <<~SRC
    class Broken
      def named = 5.minutes.agoo
      def none = Date.today + nil
      def text = Time.now - "a"
      def maybe = Date.today + (rand > 0.5 ? 1.hour : nil)
      def two = 7.divmod(2.minutes)
      def early? = Time.now < "a"
      def zone? = Time.now - Date.today
      def order = Order.new(placed_at: "tomorrow")
      def raw = Order.new.update_columns(placed_at: Date.today)
    end
  SRC

  def test_the_check_refuses_only_what_raises
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "app/models/span.rb", RUNS)
      Probe.write(root, "app/models/broken.rb", RAISES)
      Shop.sigfactory(root, "rbs")
      said = Shop.sigfactory(root, "check").first(2).join.lines.grep(%r{app/models/(?:span|broken)\.rb})
      assert_equal (2..10).map { "app/models/broken.rb:#{_1}" }, said.map { _1[/\A[^:]+:\d+/] }.uniq
    end
  end
end
