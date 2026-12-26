# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/clear_exits"

# Which defs return only values that stand apart from a local the checker
# may keep at a wrong type. What each checker makes of the shapes is in
# test/probes/clear-exits/.
class ClearExitsTest < Minitest::Test
  # An exit that does not read the unsettled local keeps the type of that
  # exit. An exit that returns the local, or a copy of it, does not.
  def test_an_exit_that_does_not_read_the_local_is_clear
    text = <<~RUBY
      def save(flag)
        params = flag ? load : fallback
        redirect_to params
        true
      end
      def keep(items)
        found = nil
        items.each { |item| found = item }
        found
      end
      def copy(items)
        found = nil
        items.each { |item| found = item }
        held = found
        held
      end
      def opened(items)
        found = nil
        items.each { |item| found = item }
        binding.local_variable_set(:found, 1)
        1
      end
      def branched(flag, items)
        found = nil
        items.each { |item| found = item }
        unless flag
          1
        else
          found
        end
      end
    RUBY
    assert Sigfactory::ClearExits.clear?(text, 1, [:params])
    refute Sigfactory::ClearExits.clear?(text, 6, [:found])
    refute Sigfactory::ClearExits.clear?(text, 11, [:found])
    refute Sigfactory::ClearExits.clear?(text, 17, [:found])
    refute Sigfactory::ClearExits.clear?(text, 23, [:found])
  end
end
