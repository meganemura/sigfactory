# frozen_string_literal: true

require "open3"

class Shop
  attr_reader :events

  def initialize(values)
    @events = []
    @values = values
  end

  def read(index)
    @events << index
    @values.fetch(index)
  end
end

# Build a Lean trace from the actual calls, including the left subtree
# of an operator even when the right subtree was skipped.
def trace(tree, events, values)
  if tree.is_a?(Integer)
    return unless events.include?(tree)

    tag = { nil => "nilV", false => "falseV", true => "trueV", item: "other" }.fetch(values.fetch(tree))
    return "(.result .#{tag})"
  end
  op, l, r = tree
  lhs = trace(l, events, values)
  rhs = trace(r, events, values)
  return unless lhs

  rhs ? "(.next #{op == '&&'} #{lhs} #{rhs})" : "(.stop #{op == '&&'} #{lhs})"
end

def obligations(tree, mask = %i[absent other])
  return { tree => mask } if tree.is_a?(Integer)

  op, l, r = tree
  obligations(l, mask & [op == "&&" ? :absent : :other]).merge(obligations(r, mask))
end

proof = File.read(File.join(__dir__, "Demand.lean")) + "\nopen Demand\n"
counts = Hash.new(0)
examples = {}
%i[left right].product(%w[&& ||], %w[&& ||]).each do |shape, outer, inner|
  if shape == :left
    tree = [outer, [inner, 0, 1], 2]
    expr = "(read(0) #{inner} read(1)) #{outer} read(2)"
  else
    tree = [outer, 0, [inner, 1, 2]]
    expr = "read(0) #{outer} (read(1) #{inner} read(2))"
  end
  scope = Class.new(Shop)
  scope.class_eval("def run = #{expr}")
  needs = obligations(tree)
  [nil, false, true, :item].repeated_permutation(3) do |values|
    shop = scope.new(values)
    result = shop.run
    events = shop.events
    abort "Unexpected evaluation order" unless events == events.sort.uniq
    boolean = [false, true].include?(result)
    passes = lambda do |i|
      mask = needs.fetch(i)
      !(mask.include?(:absent) && values[i].nil?) && !(mask.include?(:other) && values[i] == :item)
    end
    abort "Mismatch for #{expr} on #{values.inspect}" unless events.all?(&passes) == boolean
    counts[:overrejected] += 1 if boolean && !needs.keys.all?(&passes)
    counts[boolean] += 1
    tag = { nil => "nilV", false => "falseV", true => "trueV", item: "other" }.fetch(result)
    examples[[trace(tree, events, values), tag]] = true
  end
end
examples.each_key do |term, tag|
  proof << "example : valid #{term} ∧ value #{term} = .#{tag} := by simp [valid, value, truth]\n"
end
log, status = Open3.capture2e("lean", "--stdin", stdin_data: proof, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
abort counts.inspect unless counts == { true => 256, false => 256, overrejected: 100 }
puts "512 executions, #{examples.size} distinct traces, 100 valid results lost by checking skipped operands"
