# What may put a value into a member of a class that Data.define makes, beside
# the calls of `new` with a value of one class. Each case adds one way to the
# same two members, and the member's type must hold what the way leaves there.
# The controls show the types without any.
STATS = "Stats = Data.define(:count, :latest)\n"
MAKER = "class Maker\n  def stats = Stats.new(count: 1, latest: nil)\nend\n"
MADE = "class Desk\n  def make(other)\n    %s\n  end\nend\n"
BODY = "Stats = Data.define(:count, :latest) do\n%s\nend\n"
ways = [
  # The calls that make an object.
  ["control", "Stats.new(count: 2, latest: nil)"],
  ["places", 'Stats.new("two", nil)'],
  ["brackets by keyword", 'Stats[count: "two", latest: nil]'],
  ["brackets by place", 'Stats["two", nil]'],
  ["with", 'Stats.new(count: 2, latest: nil).with(count: "two")'],
  ["with on an unknown object", 'other.with(count: "two")', "Stats.new(count: 2, latest: nil)"],
  ["with a splat on an unknown object", 'other.with(**{ count: "two" })', "Stats.new(count: 2, latest: nil)"],
  ["with a string for a key", 'Stats.new(count: 2, latest: nil).with("count" => "two")'],
  ["with a merged hash", 'Stats.new(count: 2, latest: nil).with(**{ latest: 1 }.merge(count: "two"))'],
  ["a string for a key", 'Stats.new("count" => "two", latest: nil)'],
  ["a splat", 'Stats.new(*["two", nil])'],
  ["a splat behind a place", 'Stats.new("two", *[nil])'],
  ["a hash splat", 'Stats.new(**{ count: "two", latest: nil })'],
  ["brackets with a splat", 'Stats[*["two", nil]]'],
  ["brackets with a hash splat", 'Stats[**other]', '{ count: "two", latest: nil }'],
  ["an unknown class", 'other.new("two", nil)', "Stats"],
  ["brackets of an unknown class", 'other["two", nil]', "Stats"],
  ["brackets by keyword of an unknown class", 'other[count: "two", latest: nil]', "Stats"],
  ["an unknown value", "Stats.new(other, nil)", '"two"'],
  ["an unknown value in with", "Stats.new(count: 1, latest: nil).with(count: other)", '"two"'],
  # Names in place of calls.
  ["send new", 'Stats.send(:new, "two", nil)'],
  ["public_send brackets", 'Stats.public_send(:[], "two", nil)'],
  ["public_send a string of brackets", 'Stats.public_send("[]", "two", nil)'],
  ["send with", 'Stats.new(count: 1, latest: nil).public_send(:with, count: "two")'],
  ["a computed name", 'Stats.public_send(other, "two", nil)', ":[]"],
  ["a string kept in a local", "name = \"[]\"\n    Stats.public_send(name, \"two\", nil)"],
  ["a computed name on the object", 'Stats.new(count: 1, latest: nil).public_send(other, count: "two")', ":with"],
  ["a method object", 'Stats.method(:new).call("two", nil)'],
  ["a method object of brackets", 'Stats.method(:[]).call("two", nil)'],
  ["a method object of with", 'Stats.new(count: 1, latest: nil).method(:with).call(count: "two")'],
  ["a method object with to_proc", '[["two", nil]].map { Stats.method(:new).to_proc.call(*_1) }.first'],
  ["map with a method object", '["two"].map(&Data.define(:count).method(:new)).first'],
  ["reduce", '["two"].reduce(Stats) { |made, value| made.new(value, nil) }'],
  # Around initialize.
  ["allocate", "Stats.allocate"],
  ["allocate and initialize", "made = Stats.allocate\n    made.send(:initialize, count: \"two\", latest: nil)\n    made"],
  ["Marshal", 'Marshal.load(other)', 'Marshal.dump(Stats.new(count: "two", latest: nil))'],
  ["YAML", 'YAML.unsafe_load(other)', '"--- !ruby/data:Stats\ncount: two\nlatest:\n"'],
  # The class under another name.
  ["a class below", "Class.new(Stats).new(\"two\", nil)"],
  ["the class in a local", "made = Stats\n    made.new(\"two\", nil)"],
  ["the class in a list", "[Stats].map { |made| made.new(\"two\", nil) }.first"],
  ["the class by its name", 'Object.const_get(:Stats).new("two", nil)'],
  ["the class of an object", 'Stats.new(count: 1, latest: nil).class.new("two", nil)'],
  ["brackets of the class of an object", 'Stats.new(count: 1, latest: nil).class["two", nil]'],
  ["instance_exec", 'Stats.instance_exec { new("two", nil) }'],
  ["class_exec with brackets", 'Stats.class_exec { self["two", nil] }'],
  ["instance_exec with with", 'Stats.new(count: 1, latest: nil).instance_exec { with(count: "two") }'],
  ["then", 'Stats.then { _1.new("two", nil) }'],
  ["to_set", '[["two", nil]].to_h { |count, latest| [:made, Stats.new(count, latest)] }[:made]'],
  ["an eval", 'eval("Stats.new(%p, nil)" % "two")'],
  ["a string of code on the object", 'Stats.new(count: 1, latest: nil).instance_eval("with(count: %p)" % "two")'],
  # The reader.
  ["a singleton reader", "made = Stats.new(count: 1, latest: nil)\n    made = made.dup\n    made"],
  ["define_method", "Stats.define_method(:count) { \"two\" }\n    Stats.new(count: 1, latest: nil)"],
  ["class_eval", "Stats.class_eval { def count = \"two\" }\n    Stats.new(count: 1, latest: nil)"],
  ["a prepended module", "Stats.prepend(Module.new { def count = \"two\" })\n    Stats.new(count: 1, latest: nil)"],
  ["a class below with a reader", "Class.new(Stats) { def count = \"two\" }.new(1, nil)"],
  ["undef and method_missing", "Stats.class_eval { undef_method(:count); def method_missing(*) = \"two\" }\n    Stats.new(count: 1, latest: nil)"]
]
bodies = [
  ["a method in the block", "  def next = count + 1", "Stats.new(count: 1, latest: nil)"],
  ["an initialize that converts", "  def initialize(count:, latest:) = super(count: count.to_s, latest:)", "Stats.new(count: 1, latest: nil)"],
  ["an initialize that writes its parameter", "  def initialize(count:, latest:)\n    count = count.to_s\n    super\n  end", "Stats.new(count: 1, latest: nil)"],
  ["an initialize with defaults", "  def initialize(count:, latest: \"none\") = super", "Stats.new(count: 1)", "Stats#latest"],
  ["an initialize with a default that writes", "  def initialize(count:, latest: (count = \"two\")) = super", "Stats.new(count: 1)"],
  ["an initialize with a default from a call", "  def initialize(count: fallback, latest: nil) = super\n  def fallback = \"two\"", "Stats.new"],
  ["an initialize with rest", "  def initialize(**given) = super(**given, count: \"two\")", "Stats.new(latest: nil)"],
  ["an initialize by define_method", "  define_method(:initialize) { |count:, latest:| super(count: count.to_s, latest:) }", "Stats.new(count: 1, latest: nil)"],
  ["a new of its own", "  def self.new(count, latest) = super(count: count.to_s, latest:)", "Stats.new(1, nil)"],
  ["a method that makes one", "  def self.empty = new(\"none\", nil)", "Stats.empty"],
  ["a method that makes one with brackets", "  def self.empty = self[\"none\", nil]", "Stats.empty"],
  ["a method that copies", "  def named = with(count: \"two\")", "Stats.new(1, nil).named"],
  ["a method that copies self", "  def named = self.with(count: \"two\")", "Stats.new(1, nil).named"],
  ["class << self", "  class << self\n    def empty = new(\"none\", nil)\n  end", "Stats.empty"],
  ["a with of its own", "  def with(count:) = super(count: count.to_s)", "Stats.new(1, nil).with(count: 2)"],
  ["a reader of its own", "  def count = super.to_s", "Stats.new(1, nil)"],
  ["an alias over the reader", "  def label = \"two\"\n  alias count label", "Stats.new(1, nil)"],
  ["a module with an initialize", "  include(Module.new { def initialize(count:, latest:) = super(count: count.to_s, latest:) })", "Stats.new(1, nil)"],
  ["a prepended module with a reader", "  prepend(Module.new { def count = \"two\" })", "Stats.new(1, nil)"],
  ["a private_class_method", "  private_class_method :new\n  def self.of(value) = new(value, nil)", "Stats.of(\"two\")"]
]
others = [
  ["a class below with an initialize", STATS + MAKER + "class Wide < Stats\n  def initialize(count:, latest:) = super(count: count.to_s, latest:)\nend\n", "Wide.new(1, nil).count"],
  ["a class below with a reader", STATS + MAKER + "class Wide < Stats\n  def count = \"two\"\nend\n", "Wide.new(1, nil).count"],
  ["a class below made with another value", STATS + MAKER + "class Wide < Stats\nend\nclass Desk\n  def make = Wide.new(\"two\", nil)\nend\n", "Desk.new.make.count"],
  ["the superclass form", "class Stats < Data.define(:count, :latest)\nend\n" + MAKER, "Maker.new.stats.count"],
  ["the superclass form with brackets", "class Stats < Data.define(:count, :latest)\n  def self.none = self[\"none\", nil]\nend\n" + MAKER, "Stats.none.count"],
  ["the superclass of a superclass form", "class Stats < Data.define(:count, :latest)\nend\n" + MAKER + "class Desk\n  def make = Stats.superclass.new(\"two\", nil)\nend\n", "Desk.new.make.count"],
  ["made twice", STATS + MAKER + "Object.send(:remove_const, :Stats)\nStats = Data.define(:latest, :count)\nclass Desk\n  def make = Stats.new(\"two\", 1)\nend\n", "Desk.new.make.latest"],
  ["another name", STATS + MAKER + "Other = Stats\nclass Desk\n  def make = Other.new(\"two\", nil)\nend\n", "Desk.new.make.count"],
  ["a reopened class", STATS + MAKER + "class Stats\n  def count = \"two\"\nend\n", "Maker.new.stats.count"],
  ["a reopened class with an initialize", STATS + MAKER + "class Stats\n  def initialize(count:, latest:) = super(count: count.to_s, latest:)\nend\n", "Maker.new.stats.count"],
  ["an initialize of Data", STATS + MAKER + "class Data\n  alias plain with\n  def with(**given) = plain(**given.transform_values(&:to_s))\nend\n", "Maker.new.stats.with(count: 1).count"],
  ["a list that changes", STATS + "class Maker\n  def stats = Stats.new(count: [1], latest: nil)\nend\nclass Desk\n  def make = Maker.new.stats.tap { _1.count << \"two\" }\nend\n", "Desk.new.make.count"],
  ["a list that changes at its first", STATS + "class Maker\n  def stats = Stats.new(count: [1], latest: nil)\nend\nclass Desk\n  def make\n    made = Maker.new.stats\n    made.count.unshift(\"two\")\n    made.count.first\n  end\nend\n", "Desk.new.make", "Desk#make"],
  ["a list of lists", STATS + "class Maker\n  def stats = Stats.new(count: { a: [1] }, latest: nil)\nend\nclass Desk\n  def make\n    made = Maker.new.stats\n    made.count[:b] = \"two\"\n    made.count[:b]\n  end\nend\n", "Desk.new.make", "Desk#make"],
  ["one member", "Id = Data.define(:value)\nclass Desk\n  def make = [Id.new(1), Id[\"two\"]]\nend\n", "Desk.new.make.last.value", "Id#value"],
  ["one member that takes a hash", "Id = Data.define(:value)\nclass Desk\n  def make = Id.new({ value: 1 })\nend\n", "Desk.new.make.value", "Id#value"],
  ["a class handed to a module", STATS + MAKER + "module Builds\n  def build(made) = made.new(\"two\", nil)\nend\nclass Desk\n  include Builds\n  def make = build(Stats)\nend\n", "Desk.new.make.count"],
  ["a class kept in a constant hash", STATS + MAKER + "KINDS = { stats: Stats }.freeze\nclass Desk\n  def make = KINDS.fetch(:stats).new(\"two\", nil)\nend\n", "Desk.new.make.count"],
  ["a pattern", STATS + MAKER + "class Desk\n  def make(given)\n    case given\n    in Stats[count:, latest:] then count\n    end\n  end\nend\n", "Desk.new.make(Maker.new.stats)", "Desk#make"],
  ["to_h back into new", STATS + MAKER + "class Desk\n  def make = Stats.new(**Maker.new.stats.to_h.merge(count: \"two\"))\nend\n", "Desk.new.make.count"],
  ["to_h back by to_h block", STATS + MAKER + "class Desk\n  def make = Stats.new(**Maker.new.stats.to_h { |key, value| [key, value.to_s] })\nend\n", "Desk.new.make.count"],
  ["a member read after a nil test", STATS + "class Maker\n  def some = Stats.new(count: 1, latest: 2)\n  def none = Stats.new(count: nil, latest: 2)\n  def next_of(stats = none) = stats.count ? stats.count + 1 : \"none\"\nend\n", "Maker.new.next_of", "Maker#next_of"]
]
CASES = (
  ways.map { |name, way, given| ["way: #{name}", "require \"yaml\"\n" + STATS + MAKER + format(MADE, way), "Desk.new.make(#{given || "nil"}).then { |made| made.is_a?(Stats) ? made.count : made.respond_to?(:count) ? made.count : made }", "Stats#count"] } +
  bodies.map { |name, body, made, target| ["body: #{name}", format(BODY, body) + "class Desk\n  def make = #{made}\nend\n", "Desk.new.make.#{(target || "Stats#count").split("#").last}", target || "Stats#count"] } +
  others.map { |name, source, expression, target| ["other: #{name}", source, expression, target || "Stats#count"] }
).freeze
