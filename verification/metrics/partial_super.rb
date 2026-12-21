# frozen_string_literal: true

require_relative "lookup_pair"

module PartialSuper
  module_function

  def check
    mixin = Module.new { def sample = [1] + super }
    base = Class.new { def sample = [2] }
    plain = Class.new(base) { include mixin }
    twice = Class.new(base) { include mixin; prepend mixin }
    middle = Class.new(base) do
      include mixin
      prepend mixin
      def sample = [3]
    end
    shifted = Class.new(base) { include mixin; prepend mixin; prepend Module.new }
    ids = { mixin => 1, base => 2, middle => 3 }
    lines = ["import PartialSuper", "open Sigfactory SuperLookup",
             "def calls : Nat → Bool := fun n => n == 1"]
    rows = [twice, plain, middle, shifted].map do |klass|
      trace = klass.new.sample
      slots = klass.ancestors.take_while { |owner| owner != Object }.map { |owner| ids[owner] }
      term = LookupPair.term(slots)
      lines << "#guard path calls (PartialSuper.pessimistic #{term}) == some #{trace.inspect}"
      [term, trace]
    end
    raise unless rows.map(&:last) == [[1, 1, 2], [1, 2], [1, 3], [1, 1, 2]]

    rows.product(rows).each do |(a, x), (b, y)|
      lines << "#guard PartialSuper.check calls #{a} #{b} == #{x == y}"
    end
    # Unknowns before the last required hit matter even after the first hit.
    [[1, :hole, 2], [1, 1, :hole], [1, 1, 2, :hole]].each_with_index do |slots, i|
      term = LookupPair.term(slots)
      lines << "#guard PartialSuper.check calls #{rows.first.first} #{term} == #{i == 2}"
    end
    SelectorReplay.verify(lines)
    puts "4 Ruby traces, 16 pairs, 3 partial controls passed"
  end
end

PartialSuper.check if $PROGRAM_NAME == __FILE__
