# frozen_string_literal: true

require_relative "super_reach"

module SuperReachTest
  class Parent
    def read(*) = :enter
    def check(*) = :enter
  end

  class Child < Parent
    def read(a, b)
      return false if a.call || b.call
      super
    end

    def check(a)
      raise unless a.call
      super
    end
  end

  def self.observe
    yield == false ? ".early" : ".enter"
  rescue RuntimeError
    ".raised"
  end

  def self.check
    child = Child.new
    lines = ["import SuperReach", "open Sigfactory.SuperReach"]
    tests = [[nil, "(some (.returns .nil_))"], [false, "(some (.returns .false_))"],
             [0, "(some (.returns (.other 0)))"], ["", "(some (.returns (.string 1)))"],
             [:raise, "(some .raises)"]]
    tests.each do |x, a|
      left = -> { x == :raise ? raise : x }
      lines << "#guard unlessRaise #{a} true == #{observe { child.check(left) }}"
      tests.each do |y, b|
        called = false
        right = lambda do
          called = true
          y == :raise ? raise : y
        end
        result = observe { child.read(left, right) }
        raise unless called == !x
        lines << "#guard either #{a} #{b} == #{result}"
      end
    end
    def child.raise = nil
    raise unless child.check(-> { false }) == :enter
    lines << "#guard unlessRaise (some (.returns .false_)) false == .unknown"
    lines << "#guard either (some (.returns (.other 0))) none == .early"
    lines << "#guard either (some (.returns .nil_)) none == .unknown"
    lines << "#guard Sigfactory.SuperReach.compare .unknown none none == none"
    lines << "#guard Sigfactory.SuperReach.compare .early none none == some false"
    SelectorReplay.verify(lines)
    puts "30 Ruby comparisons, override and unknown controls passed"
  end
end

SuperReachTest.check if $PROGRAM_NAME == __FILE__
