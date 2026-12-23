# frozen_string_literal: true

# `initialize(item)` with one shown `Box.new(1)`, and a way that Ruby itself
# or a class of Ruby's gives it another value with no `new` in the text.
# The type asked is that of the reader.
HELD = "  def initialize(item) = @item = item\n  def item = @item\n"
GO = "def go = Box.new(1)\n"
CASES = [
  ["control", "class Box\n#{HELD}end\n#{GO}", "Box.new(1).item", "Box#item"],
  ["raise with a message", "class Box < StandardError\n#{HELD}end\n#{GO}def odd\n  raise Box, :odd\nrescue Box => error\n  error\nend\n", "odd.item", "Box#item"],
  ["exception with a message", "class Box < StandardError\n#{HELD}end\n#{GO}def odd = Box.exception(:odd)\n", "odd.item", "Box#item"],
  ["exception on an error", "class Box < StandardError\n#{HELD}end\n#{GO}def odd = Box.new(1).exception(:odd)\n", "(odd; Box.exception(:odd)).item", "Box#item"],
  ["a thread raises", "class Box < StandardError\n#{HELD}end\n#{GO}def odd\n  Thread.current.raise(Box, :odd)\nrescue Box => error\n  error\nend\n", "odd.item", "Box#item"],
  ["a timeout raises", "require \"timeout\"\nclass Box < StandardError\n#{HELD}end\n#{GO}def odd\n  Timeout.timeout(0.01, Box, :odd) { sleep 1 }\nrescue Box => error\n  error\nend\n", "odd.item", "Box#item"],
  ["a fiber raises", "class Box < StandardError\n#{HELD}end\n#{GO}def odd\n  Fiber.new { Fiber.yield }.tap(&:resume).raise(Box, :odd)\nrescue Box => error\n  error\nend\n", "odd.item", "Box#item"],
  ["a class below, by Class.new", "class Box\n#{HELD}end\n#{GO}def odd = Class.new(Box).new(:odd)\n", "odd.item", "Box#item"],
  ["a class below, by a plain super", "class Box\n#{HELD}end\n#{GO}class Crate < Box\n  def initialize(other) = super\nend\ndef odd = Crate.new(:odd)\n", "odd.item", "Box#item"],
  ["a class below, by a super with a value", "class Box\n#{HELD}end\n#{GO}class Crate < Box\n  def initialize = super(:odd)\nend\n", "Crate.new.item", "Box#item"],
  ["new of self in a class method", "class Box\n#{HELD}  def self.of(item) = new(item)\nend\n#{GO}def odd = Box.of(:odd)\n", "odd.item", "Box#item"],
  ["new with no receiver in the singleton class", "class Box\n#{HELD}  class << self\n    def [](item) = new(item)\n  end\nend\n#{GO}def odd = Box[:odd]\n", "odd.item", "Box#item"],
  ["new on the class of an object", "class Box\n#{HELD}  def with(item) = self.class.new(item)\nend\n#{GO}def odd = Box.new(1).with(:odd)\n", "odd.item", "Box#item"],
  ["new on a class in a hash", "class Box\n#{HELD}end\n#{GO}KINDS = { box: Box }.freeze\ndef odd(kind) = KINDS.fetch(kind).new(:odd)\n", "odd(:box).item", "Box#item"],
  ["new on a class from a text", "class Box\n#{HELD}end\n#{GO}def odd(name) = Object.const_get(name).new(:odd)\n", "odd('Box').item", "Box#item"],
  ["new by yield of the class", "class Box\n#{HELD}  def self.each_kind = yield(self)\nend\n#{GO}def odd = Box.each_kind { |kind| kind.new(:odd) }\n", "odd.item", "Box#item"],
  ["new by a safe call", "class Box\n#{HELD}end\n#{GO}def odd(kind) = kind&.new(:odd)\n", "odd(Box).item", "Box#item"],
  ["new by the short call", "class Box\n#{HELD}  define_singleton_method(:call) { |item| allocate.tap { |box| box.instance_exec(item) { |it| initialize(it) } } }\nend\n#{GO}def odd = Box.(:odd)\n", "odd.item", "Box#item"],
  ["initialize of an allocated object", "class Box\n#{HELD}end\n#{GO}def odd = Box.allocate.tap { |box| box.send(:initialize, :odd) }\n", "odd.item", "Box#item"],
  ["initialize by an alias", "class Box\n#{HELD}  alias set initialize\n  public :set\nend\n#{GO}def odd = Box.allocate.tap { |box| box.set(:odd) }\n", "odd.item", "Box#item"],
  ["initialize by its method object", "class Box\n#{HELD}end\n#{GO}def odd = Box.allocate.tap { |box| Box.instance_method(:initialize).bind_call(box, :odd) }\n", "odd.item", "Box#item"],
  ["open of a class below StringIO", "require \"stringio\"\nclass Box < StringIO\n  def initialize(item)\n    @item = item\n    super(item.to_s)\n  end\n  def item = @item\nend\n#{GO}def odd = Box.open(:odd)\n", "odd.item", "Box#item"],
  ["a set of a class below Set", "require \"set\"\nclass Box < Set\n  def initialize(item = nil)\n    @item = item\n    super()\n  end\n  def item = @item\nend\n#{GO}def odd = Box[:odd]\n", "odd.item", "Box#item"],
  ["to_set with a class", "require \"set\"\nclass Box\n#{HELD}end\n#{GO}def odd = [:odd].to_set(Box)\n", "odd.item", "Box#item"],
  ["a class below Struct, by brackets", "class Box < Struct.new(:size)\n  def initialize(item)\n    @item = item\n    super\n  end\n  def item = @item\nend\n#{GO}def odd = Box[:odd]\n", "odd.item", "Box#item"],
  ["a class below Data, by brackets", "class Box < Data.define(:item)\n  def initialize(item:) = super(item: item)\nend\ndef go = Box.new(item: 1)\ndef odd = Box[item: :odd]\n", "odd.item", "Box#item"],
  ["a class below Data, by with", "class Box < Data.define(:item)\n  def initialize(item:) = super(item: item)\nend\ndef go = Box.new(item: 1)\ndef odd = go.with(item: :odd)\n", "odd.item", "Box#item"],
  ["a class below Data, by position", "class Box < Data.define(:item)\n  def initialize(item:) = super(item: item)\nend\ndef go = Box.new(item: 1)\ndef odd = Box.new(:odd)\n", "odd.item", "Box#item"],
  ["a class below Module, by a def", "class Box < Module\n#{HELD}end\n#{GO}def odd = [Box].sum(0) { |kind| kind.new(:odd).item == :odd ? 1 : 0 }\n", "Box.new(:odd).item", "Box#item"],
  ["a class below a delegate class", "require \"delegate\"\nclass Box < DelegateClass(Array)\n  def initialize(item)\n    @item = item\n    super([])\n  end\n  def item = @item\nend\n#{GO}def odd = Box.new(1).class.new(:odd)\n", "odd.item", "Box#item"],
  ["a class that a library makes, by its name in JSON", "require \"json\"\nclass Box\n#{HELD}  def self.json_create(data) = new(data.fetch(\"item\").to_sym)\nend\n#{GO}def odd = JSON.parse('{\"json_class\":\"Box\",\"item\":\"odd\"}', create_additions: true)\n", "odd.item", "Box#item"]
].freeze
