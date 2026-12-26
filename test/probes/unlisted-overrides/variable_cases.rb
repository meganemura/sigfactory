# frozen_string_literal: true

# An instance variable that a class below writes, where the class statement
# does not show the write or the superclass.
B0 = "class A\n  def initialize\n    @x = \"t\"\n  end\n\n  def x = @x\nend\nclass B < A\nend\n"
CASES = [
 ["written in the body of a subclass", "#{B0}class B\n  def initialize\n    @x = 1\n  end\nend\n", "B.new.x", "::A#x"],
 ["written in a class_eval of a subclass", "#{B0}B.class_eval do\n  def initialize\n    @x = 1\n  end\nend\n", "B.new.x", "::A#x"],
 ["written in a class made from the class", "#{B0}C = Class.new(A) do\n  def initialize\n    @x = 1\n  end\nend\n", "C.new.x", "::A#x"],
 ["written in a class made from a parameter", "#{B0}class Go\n  def self.go(k) = Class.new(k) { def initialize = @x = 1 }\nend\n", "Go.go(A).new.x", "::A#x"],
 ["written in a class whose parent is a value", "#{B0}P = A\nclass C < P\n  def initialize\n    @x = 1\n  end\nend\n", "C.new.x", "::A#x"],
 ["written in a class whose parent is a call", "#{B0}def pick = A\nclass C < pick\n  def initialize\n    @x = 1\n  end\nend\n", "C.new.x", "::A#x"],
 ["written in a module included in a subclass", "#{B0}module M\n  def initialize\n    @x = 1\n  end\nend\nclass B\n  include M\nend\n", "B.new.x", "::A#x"],
 ["written in a def of a def", "#{B0}class B\n  def go\n    def again = @x = 1\n    again\n    self\n  end\nend\n", "B.new.go.x", "::A#x"],
 ["written in an if of the body", "#{B0}class B\n  if true\n    def initialize\n      @x = 1\n    end\n  end\nend\n", "B.new.x", "::A#x"],
 ["written in a define_method", "#{B0}class B\n  define_method(:initialize) { @x = 1 }\nend\n", "B.new.x", "::A#x"],
 ["written on the singleton of a subclass", "class A\n  def self.x = @x ||= \"t\"\nend\nclass B < A\nend\ndef B.set = @x = 1\n", "B.set; B.x", "::A.x"],
 ["written in a made class's singleton", "class A\n  def self.x = @x ||= \"t\"\nend\nC = Class.new(A) do\n  @x = 1\nend\n", "C.x", "::A.x"],
 ["written in class << of a subclass", "class A\n  def self.x = @x ||= \"t\"\nend\nclass B < A\nend\nclass << B\n  def set = @x = 1\nend\n", "B.set; B.x", "::A.x"],
 ["control: another class", "#{B0}D = Class.new(StandardError) do\n  def set = @x = 1\nend\n", "A.new.x", "::A#x"],
]
