# frozen_string_literal: true

require_relative "../lean/selector_replay"

module GuardedSuper
  module Wrapper
    def read(x) = x || super
  end

  def self.reader(text)
    Class.new do
      prepend Wrapper
      define_method(:read) { |_x| text }
    end.new
  end

  def self.check
    old = reader("old")
    fresh = reader("fresh")
    lines = ["import GuardedSuper", "open Sigfactory.GuardedSuper Sigfactory.ControllerRenders",
             "open Sigfactory.SuperResult Sigfactory.PartialSuper",
             "def unknown (x : Value) := run wrapper (inputs x) (pessimistic [some (.body 0), none])"]
    [[nil, ".nil_"], [false, ".false_"], [true, ".other 1"], [0, ".other 2"],
     ["", ".string 3"], ["old", ".string 1"], ["fresh", ".string 2"], [[], ".other 3"]].each do |x, term|
      a = old.read(x)
      b = fresh.read(x)
      args = "(result (#{term}) 1) (result (#{term}) 2)"
      lines << "#guard diff id #{args} == some #{a != b}"
      lines << "#guard diff truthy #{args} == some #{!!a != !!b}"
      expected = x ? "(some false)" : "none"
      lines << "#guard diff id (result (#{term}) 1) (unknown (#{term})) == #{expected}"
    end
    SelectorReplay.verify(lines)
    puts "8 inputs, 16 Ruby comparisons and 8 missing-parent controls passed"
  end
end

GuardedSuper.check if $PROGRAM_NAME == __FILE__
