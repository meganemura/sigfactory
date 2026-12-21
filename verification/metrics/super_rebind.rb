# frozen_string_literal: true

require_relative "../lean/selector_replay"

module SuperRebind
  class Parent
    def many(x) = x
    def pair(x:, y:) = [x, y]
    def pos(x) = x
    def kw(x:) = x
  end

  class Child < Parent
    attr_accessor :replacement

    def many(x)
      x = true
      x = "text" if replacement
      x = nil if replacement.nil?
      super
    end

    def pair(x:, y:)
      x = replacement if replacement
      super
    end

    def pos(x = false)
      x = replacement unless replacement == :skip
      super
    end

    def kw(x: false)
      x = replacement unless replacement == :skip
      super
    end
  end

  def self.check
    child = Child.new
    tokens = {nil => 0, false => 1, true => 2, "text" => 3}
    lines = ["import Rebind", "open Rebind Constructor Defaults",
             "def boolean : Ty := ⟨.bool, []⟩",
             "def nullable : Ty := ⟨.bool, [.nil]⟩",
             "#guard Rebind.check boolean nullable nullable .bool",
             "#guard !Rebind.check boolean nullable boolean .bool",
             "#guard !Rebind.check boolean boolean boolean .nil"]
    [*tokens.keys, :skip].repeated_permutation(2) do |initial, write|
      child.replacement = write
      pos = initial == :skip ? child.pos : child.pos(initial)
      kw = initial == :skip ? child.kw : child.kw(x: initial)
      bound = tokens.fetch(initial == :skip ? false : initial)
      change = write == :skip ? "none" : "(some #{tokens.fetch(write)})"
      [["none", pos], ["(some 5)", kw]].each do |key, actual|
        lines << "#guard packet #{key} (edit #{bound} #{change}) == packet #{key} #{tokens.fetch(actual)}"
      end
    end
    [[true, [2, 3]], [false, [2]], [nil, [2, 0]]].each do |flag, writes|
      child.replacement = flag
      lines << "#guard finalValue 1 #{writes.inspect} == #{tokens.fetch(child.many(false))}"
      raise unless child.pair(y: "text", x: false) == [flag || false, "text"]
    end
    SelectorReplay.verify(lines)
    puts "56 Ruby comparisons and 3 contract controls passed"
  end
end

SuperRebind.check if $PROGRAM_NAME == __FILE__
