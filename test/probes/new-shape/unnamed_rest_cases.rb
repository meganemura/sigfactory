# frozen_string_literal: true

# A keyword rest with no name is handed on, and the value reaches a method
# that another call gives an Integer. In the form of bin/probe.
kept = "class C\n  def initialize(a:)\n    @a = a\n  end\n  def a = @a\nend\n"
CASES = [
  ["a new on a value", "#{kept}class U\n  def go = C.new(a: 1)\n  def all(k, **) = k.new(**)\nend\n", "U.new.all(C, a: \"s\").a", "C#a"],
  ["a new beside another keyword", "#{kept.sub("a:", "a:, b: 1")}class U\n  def go = C.new(a: 1)\n  def all(k, **) = k.new(b: 2, **)\nend\n", "U.new.all(C, a: \"s\").a", "C#a"],
  ["a new on the class", "#{kept}class U\n  def go = C.new(a: 1)\n  def all(**) = C.new(**)\nend\n", "U.new.all(a: \"s\").a", "C#a"],
  ["a super", "#{kept}class D < C\n  def initialize(**)\n    super(**)\n  end\nend\nclass U\n  def go = C.new(a: 1)\nend\n", "D.new(a: \"s\").a", "C#a"],
  ["a super with a keyword beside", "#{kept.sub("a:", "a:, b: 1")}class D < C\n  def initialize(**)\n    super(b: 2, **)\n  end\nend\nclass U\n  def go = C.new(a: 1)\nend\n", "D.new(a: \"s\").a", "C#a"],
  ["a private method with a default", "class U\n  def go = kept(a: 1)\n  def all(**) = kept(**)\n\n  private\n\n  def kept(a: 2) = a\nend\n", "U.new.all(a: \"s\")", "U#kept"],
  ["no rest (typed)", "#{kept}class U\n  def go = C.new(a: 1)\nend\n", "U.new.go.a", "C#a"]
].freeze
