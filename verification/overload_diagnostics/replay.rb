# frozen_string_literal: true

# Run from a checkout of the candidate using its own checker and Shop.
# SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest /absolute/path/to/replay.rb
# Repeat with steep. STRICT_REDUCTION=1 also requires all six plausible
# calls to be suppressed. This optional target is separate from safety.
#
# For the two possible no-block results of Order.find(ids), a single
# unchanged result cannot fill both slots in pair. A later reassignment
# must not affect any earlier read. Keep one finding on each such line.
# A plausible call can succeed on at least one path and still fail on
# another. Counts describe synthetic call sites, not application rates.
require "test_helper"
class OverloadMatrix < Minitest::Test
  def test_suppression
    src = <<~RUBY
      class Probe
        def calls(ids)
          wanted = Order.find(ids)
          wanted.first # plausible
          wanted.first(1, 2) # keep
          wanted.first("bad") # keep
          wanted.nmae # keep
          wanted.first(1) # plausible
          wanted.map { |x| x } # plausible
          wanted.map(1) { |x| x } # keep
          wanted&.first("bad") # keep
          wanted&.first(1) # plausible
          wanted.first(*[1, 2]) # keep
        end
        def alias_only(ids)
          wanted = Order.find(ids)
          copy = wanted
          pair(wanted, wanted) # keep
          pair(wanted, copy) # keep
          pair(copy, wanted) # keep
        end
        def reassigned(ids)
          wanted = Order.find(ids)
          copy = wanted
          pair(wanted, wanted) # keep
          pair(wanted, copy) # keep
          pair(copy, wanted) # keep
          copy = Order.find(1)
          pair(copy, wanted) # plausible
          pair(Order.find(1), wanted) # plausible
          pair(Order.find(1), Order.find(2)) # keep
        end
      end
    RUBY
    sig = <<~RBS
      class Probe
        def calls: (untyped ids) -> untyped
        def alias_only: (untyped ids) -> untyped
        def reassigned: (untyped ids) -> untyped
        def pair: (Order, Array[Order]) -> void
      end
    RBS
    rows = Probe.check(src, rbs: sig)
    actual = rows.map(&:line).sort
    keep, plausible = %w[keep plausible].map do |tag|
      src.lines.each_with_index.filter_map { |line, i| i + 1 if line.chomp.end_with?("# " + tag) }
    end
    assert_equal [13, 6], [keep.size, plausible.size]
    puts "Required warnings retained #{(keep & actual).size}/#{keep.size}"
    puts "Plausible calls suppressed #{(plausible - actual).size}/#{plausible.size}"
    rows.each { |row| puts "#{row.line} #{row.message}" }
    assert_equal [], actual - (keep + plausible)
    assert_equal actual.uniq, actual
    assert_equal [], keep - actual
    assert_equal keep, actual if ENV["STRICT_REDUCTION"] == "1"
  end
end
