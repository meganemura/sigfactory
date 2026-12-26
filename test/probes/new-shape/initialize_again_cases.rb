# frozen_string_literal: true

# A method that calls initialize runs it again on the same object.
CASES = [
  ["J1 reset", "class C\n  def initialize(a)\n    @a = a\n  end\n  def reset(x) = initialize(x)\n  def a = @a\nend\nclass U\n  def go = C.new(1)\n  def two = C.new(1).tap { _1.reset(\"s\") }\nend\n", "U.new.two.a", "C#a"],
  ["J2 literal", "class C\n  def initialize(a)\n    @a = a\n  end\n  def reset = initialize(\"s\")\n  def a = @a\nend\nclass U\n  def go = C.new(1)\nend\n", "C.new(1).tap(&:reset).a", "C#a"],
  ["J3 in a class below", "class C\n  def initialize(a)\n    @a = a\n  end\n  def a = @a\nend\nclass D < C\n  def reset = initialize(\"s\")\nend\nclass U\n  def go = C.new(1)\nend\n", "D.new(1).tap(&:reset).a", "C#a"],
  ["J4 same type", "class C\n  def initialize(a)\n    @a = a\n  end\n  def reset = initialize(2)\n  def a = @a\nend\nclass U\n  def go = C.new(1)\nend\n", "C.new(1).tap(&:reset).a", "C#a"],
  ["J5 wrong count", "class C\n  def initialize(a)\n    @a = a\n  end\n  def reset(x) = self.initialize(*x)\n  def a = @a\nend\nclass U\n  def go = C.new(1)\nend\n", "C.new(1).tap { _1.reset([\"s\"]) }.a", "C#a"],
  ["J6 instance_exec", "class C\n  def initialize(a)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1)\n  def on(c) = c.instance_exec { initialize(\"s\") }\nend\n", "C.new(1).tap { U.new.on(_1) }.a", "C#a"],
].freeze
