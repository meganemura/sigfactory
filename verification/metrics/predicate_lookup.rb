# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = [<<~LEAN]
  import PredicateLookup
  open Sigfactory.PredicateReads Sigfactory.PredicateLookup
  #guard run (fun i => [0,1,2][i]?) (lookup 0 [0,1,2]) == none
  #guard run (fun i => [0,2][i]?) (lookup 0 [0,2,1]) == none
LEAN

counts = Hash.new(0)
(1...16).each do |mask|
  4.times do |edit|
    parent = Class.new
    mixin = Module.new
    child = Class.new(parent) { include mixin }
    first = Module.new
    child.prepend(first)
    chain = [first, child, mixin, parent]
    raise unless child.ancestors.take(4) == chain
    object = child.new
    chain.each_with_index do |owner, id|
      owner.define_method(:marker) { id } if mask[id] == 1
    end
    slots = -> { chain.each_with_index.map { |owner, i| owner.instance_methods(false).include?(:marker) ? i + 2 : 0 } }
    before = slots.call
    target = object.marker
    raise unless object.method(:marker).owner == chain.fetch(target)
    if mask[edit] == 1
      chain[edit].send(:remove_method, :marker)
    else
      chain[edit].define_method(:marker) { edit }
    end
    after = slots.call
    current = object.respond_to?(:marker) ? object.marker : nil
    same = current == target
    raise unless same == (edit > target)
    counts[same ? :reused : edit < target ? :shadowed : :removed] += 1
    path = (0..target).to_a
    program = "(lookup #{target} [0,1,2,3])"
    lines << "#guard run (fun i => #{before}[i]?) #{program} == some (true, #{path})"
    lines << "#guard (run (fun i => #{after}[i]?) #{program}).map Prod.fst == #{current ? "some #{same}" : "none"}"
    lines << "#guard (#{path} : List Nat).all (fun k => #{before}[k]? == #{after}[k]?) == #{same}"
  end
end
SelectorReplay.verify(lines)
puts counts
