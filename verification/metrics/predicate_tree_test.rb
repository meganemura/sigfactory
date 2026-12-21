# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_tree"

class PredicateTreeTest < Minitest::Test
  def test_candidates
    source = <<~RUBY
      class C
        private def field = @x
        def dup? = true
        def dup? = false
        def self.only = 1
        def check
          return if field
          return if dup?
          return if only
          each { break if field }
        end
        def self.check
          return if field
        end
      end
    RUBY
    assert_equal({field: 1, ambiguous: 1, no_local_def: 1, block: 1, outside_instance_def: 1},
                 PredicateBodies.count([source]))
  end

  def test_order
    lines = ["import PredicateTree", "open Sigfactory.PredicateTree"]
    {
      "leaf(0) && (leaf(1) || leaf(2))" => ->(f) { f[0] && (f[1] || f[2]) },
      "(leaf(0) || leaf(1)) && leaf(2)" => ->(f) { (f[0] || f[1]) && f[2] }
    }.each do |source, run|
      leaves = []
      tree = PredicateTree.lower(Prism.parse(source).value.statements.body.first, leaves)
      assert_equal [:call_node] * 3, leaves
      [nil, false, 0, ""].repeated_permutation(3) do |values|
        seen = []
        result = run.call(->(i) { seen << i; values.fetch(i) })
        env = values.map { |v| "some #{!!v}" }.join(", ")
        lines << "#guard decideTree (fun i => [#{env}][i]?.join) #{tree} == some (#{!!result}, #{seen})"
      end
    end
    lines << "#guard decideTree (fun i => if i == 0 then some false else none) (.gate true (.leaf 0) (.leaf 1)) == some (false, [0])"
    lines << "#guard decideTree (fun i => if i == 0 then some false else none) (.gate false (.leaf 0) (.leaf 1)) == none"
    SelectorReplay.verify(lines)
  end
end
