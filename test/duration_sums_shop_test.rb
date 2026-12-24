# frozen_string_literal: true

require "test_helper"

# A sum with a length of time in the booted shop: the check says nothing of
# one that runs, and refuses the others.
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
    end
  SRC
  RAISES = <<~SRC
    class Broken
      def named = 5.minutes.agoo
      def none = Date.today + nil
      def text = Time.now - "a"
      def maybe = Date.today + (rand > 0.5 ? 1.hour : nil)
      def two = 7.divmod(2.minutes)
    end
  SRC

  def test_the_check_refuses_only_what_raises
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "app/models/span.rb", RUNS)
      Probe.write(root, "app/models/broken.rb", RAISES)
      Shop.sigfactory(root, "rbs")
      said = Shop.sigfactory(root, "check").first(2).join.lines.grep(%r{app/models/(?:span|broken)\.rb})
      assert_equal (2..6).map { "app/models/broken.rb:#{_1}" }, said.map { _1[/\A[^:]+:\d+/] }.uniq
    end
  end
end
