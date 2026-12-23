A1 = "class A\n  def title = \"t\"\n  def label = title\nend\n"
G = ->(b) { "class Go\n  def go\n    #{b}\n  end\nend\n" }
CASES = [
  ["ctl family", "#{A1}class B < A\n  def title = 1\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["ctl library", "class Id\n  def to_s = :id\n  def label = to_s\nend\n", "Id.new.label", "::Id#label"],
  # a def that may not run, or is taken away: the method behind answers
  ["def in a false if", "#{A1}class B < A\n  if RUBY_VERSION < \"2\"\n    def title = 1\n  end\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["def unless method_defined", "#{A1}class B < A\n  unless method_defined?(:title)\n    def title = 1\n  end\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["def with a modifier if", "#{A1}class B < A\n  def title = 1 if defined?(Nope)\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["library def unless method_defined", "class Id\n  unless method_defined?(:to_s)\n    def to_s = :id\n  end\n  def label = to_s\nend\n", "Id.new.label", "::Id#label"],
  ["remove_method", "#{A1}class B < A\n  def title = 1\n  remove_method :title\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["remove_method of library", "class Id\n  def to_s = :id\n  remove_method :to_s\n  def label = to_s\nend\n", "Id.new.label", "::Id#label"],
  ["remove_method from outside", "#{A1}class B < A\n  def title = 1\n  def two = title\nend\nB.send(:remove_method, :title)\n", "B.new.two", "::B#two"],
  ["class in a false if", "#{A1}class B < A\n  def two = title\nend\nif defined?(Nope)\n  class B\n    def title = 1\n  end\nend\n", "B.new.two", "::B#two"],
  ["reopened in a file not loaded", {"probe.rb" => "#{A1}class B < A\n  def two = title\nend\n", "extra.rb" => "class B\n  def title = 1\nend\n"}, "B.new.two", "::B#two"],
  ["file returns first", {"probe.rb" => "require_relative 'extra'\n#{A1}class B < A\n  def two = title\nend\nrequire_relative 'extra'\n", "extra.rb" => "return unless defined?(Nope)\nclass B\n  def title = 1\nend\n"}, "B.new.two", "::B#two"],
  ["called in the class body before", "#{A1}class B < A\n  FIRST = new.title\n  def title = 1\nend\n", "B::FIRST", "::B#title"],
  # library modules mixed in below
  ["Comparable below ==", "class Id\n  def ==(other) = :same\n  def label(x) = self == x\nend\nclass Sub < Id\n  include Comparable\n  def <=>(other) = 0\nend\n", "Sub.new.label(1)", "::Id#label"],
  ["Enumerable below count", "class Id\n  def count = :many\n  def label = count\nend\nclass Sub < Id\n  include Enumerable\n  def each = yield(1)\nend\n", "Sub.new.label", "::Id#label"],
  ["Comparable extended on it", "class Id\n  def ==(other) = :same\n  def <=>(other) = 0\n  def label(x) = self == x\nend\n#{G.("Id.new.extend(Comparable)")}", "Go.new.go.label(1)", "::Id#label"],
  ["Enumerable below select", "class Id\n  def select = :s\n  def label = select\nend\nclass Sub < Id\n  include Enumerable\n  def each = yield(1)\nend\n", "Sub.new.label", "::Id#label"],
  ["Enumerable extended below, class side", "class Id\n  def self.count = :many\n  def self.label = count\nend\nclass Sub < Id\n  extend Enumerable\n  def self.each = yield(1)\nend\n", "Sub.label", "::Id.label"],
  ["Comparable prepended", "class Id\n  prepend Comparable\n  def ==(other) = :same\n  def <=>(other) = 0\n  def label(x) = self == x\nend\n", "Id.new.label(1)", "::Id#label"],
  # super into what the skeleton does not say
  ["super to define_method", "class A\n  define_method(:to_s) { :a }\nend\nclass B < A\n  def to_s = super\nend\n", "B.new.to_s", "::B#to_s"],
  ["super to define_method in a loop", "class A\n  %i[to_s inspect].each { |n| define_method(n) { n } }\nend\nclass B < A\n  def to_s = super\nend\n", "B.new.to_s", "::B#to_s"],
  ["super to def_delegator", "require \"forwardable\"\nclass A\n  extend Forwardable\n  def initialize = @x = [1]\n  def_delegator :@x, :first, :to_s\nend\nclass B < A\n  def to_s = super\nend\n", "B.new.to_s", "::B#to_s"],
  ["super to a struct member", "class B < Struct.new(:hash)\n  def hash = super\nend\n", "B.new(\"h\").hash", "::B#hash"],
  ["super to an include call", "module M\n  def to_s = :m\nend\nclass B\n  def to_s = super\nend\nB.include(M)\n", "B.new.to_s", "::B#to_s"],
  ["super to a sent include", "module M\n  def to_s = :m\nend\nclass B\n  def to_s = super\nend\nB.send(:include, M)\n", "B.new.to_s", "::B#to_s"],
  ["super to attr_reader of a splat", "class A\n  NAMES = %i[hash].freeze\n  attr_reader(*NAMES)\n  def initialize = @hash = \"h\"\nend\nclass B < A\n  def hash = super\nend\n", "B.new.hash", "::B#hash"],
  # library methods that run the project's
  ["message by to_s, super", "class Broken < StandardError\n  def to_s = :broken\n  def message = super\nend\n", "Broken.new.message", "::Broken#message"],
  ["message by to_s, below", "class Broken < StandardError\n  def message = super\nend\nclass Worse < Broken\n  def to_s = :worse\nend\n", "Worse.new.message", "::Broken#message"],
  ["message by to_s, read", "class Broken < StandardError\n  def to_s = :broken\n  def label = message\nend\n", "Broken.new.label", "::Broken#label"],
  ["super ctl message", "class Broken < StandardError\n  def message = super\nend\n", "Broken.new.message", "::Broken#message"]
].freeze
