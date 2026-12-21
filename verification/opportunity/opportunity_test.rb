# frozen_string_literal: true

# The closure is the claim under every ranking, so it is checked against a
# plain definition of the least fixpoint on random graphs.
require "minitest/autorun"
require "hegel"
require_relative "compare"
require_relative "rank"

class OpportunityTest < Minitest::Test
  include Hegel::Syntax::Methods

  def closure(rows) = OpportunityGraph::Closure.new(rows.map { |slot, needs| { "slot" => slot, "type" => nil, "needs" => needs } })

  def test_a_slot_needs_every_gap_and_a_cycle_never_types_itself
    graph = closure("m:A#a" => ["contract:X#y", "m:A#b"], "m:A#b" => ["core:z"], "m:A#c" => ["m:A#d"], "m:A#d" => ["m:A#c"])

    assert_equal [["m:A#b"], ["m:A#a", "m:A#b"]], [["core:z"], ["core:z", "contract:X#y"]].map { graph.typed(_1).sort }
    assert_equal({ "m:A#a" => :both, "m:A#b" => :core, "m:A#c" => :cycle, "m:A#d" => :cycle }, OpportunityRank.classes(graph))
  end

  def test_an_unknown_continuation_splits_the_two_bounds
    graph = closure("m:A#a" => ["contract:X#y", "after:size"])

    assert_equal [1, 0], OpportunityRank.reach(graph, ["contract:X#y"])
  end

  def test_the_pair_that_gives_more_together_is_found
    graph = closure("m:A#a" => ["contract:X#render", "contract:X#respond_to"], "m:A#b" => ["contract:X#render"])

    assert_equal [[1, 2, "*#render", "*#respond_to"]], OpportunityRank.pairs([graph], ["*#render", "*#respond_to"], 5)
  end

  def test_the_least_fixpoint
    names = (0..7).map { "m:A#m#{_1}" }
    gaps = (0..4).map { "core:g#{_1}" }
    Hegel.test do |tc|
      rows = names.to_h { |name| [name, tc.draw(arrays(sampled_from(names + gaps), max_size: 4)).uniq] }
      closed = tc.draw(arrays(sampled_from(gaps), max_size: 5)).uniq
      known = closed.dup
      while (more = names.find { |name| !known.include?(name) && (rows[name] - known).empty? })
        known << more
      end

      assert_equal (known - closed).sort, closure(rows).typed(closed).sort
    end
  end

  def test_two_changes_are_compared_by_their_slots
    base = { "a" => "::String", "b" => nil, "c" => nil, "d" => nil }
    one = base.merge("b" => "::Integer")
    both = one.merge("c" => "::Integer", "d" => "::Integer", "a" => "::Symbol")

    joint = OpportunityCompare.joint(base, one, base, both)
    assert_equal [[1, 2, 1, 4], [1, 0, 3], 0, %w[c d], [], 2], joint.values_at(:typed, :gained, :overlap, :only_together, :missing_together, :interaction)
    assert_equal({ "a" => ["::String", "::Symbol"] }, OpportunityCompare.pair(base, both)[:changed])
  end
end
