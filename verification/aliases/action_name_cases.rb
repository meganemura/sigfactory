# frozen_string_literal: true

# `:new` in a place that names an action (`only:`, `except:`, `action:`, an
# argument of `render`, `test`, `describe`, `context`, or `it`, beside `==`)
# need not open every `initialize`. In each form here a call takes the name
# from that place and builds a Box with :odd.
BOX = "class Box\n  def initialize(item) = @item = item\n  def item = @item\nend\ndef go = Box.new(1)\n"
OPTIONS = "#{BOX}OPTIONS = { only: :new }.freeze\n"
CASES = [
  ["control", BOX, "Box.new(1).item", "Box#item"],
  ["control: a filter", "#{BOX}class Desk\n  def self.before(name, **) = name\n  before :go, only: %i[new create]\nend\n", "Box.new(1).item", "Box#item"],
  ["a keyword that a send takes", "#{BOX}class Desk\n  def make(action:, item:) = Box.public_send(action, item)\n  def odd = make(action: :new, item: :odd)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["a private method's keyword that a send takes", "#{BOX}class Desk\n  def odd = make(action: :new, item: :odd)\n\n  private\n\n  def make(action:, item:) = Box.public_send(action, item)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["a table's value that a send takes", "#{OPTIONS}def odd = Box.public_send(OPTIONS[:only], :odd)\n", "odd.item", "Box#item"],
  ["a table's fetch that a send takes", "#{OPTIONS}def odd = Box.public_send(OPTIONS.fetch(:only), :odd)\n", "odd.item", "Box#item"],
  ["a table's value for a method object", "#{OPTIONS}def odd = Box.method(OPTIONS[:only]).call(:odd)\n", "odd.item", "Box#item"],
  ["a table's value as a block", "#{OPTIONS}def odd = [Box].map { |kind| kind }.each_with_object(:odd).map(&OPTIONS[:only]).first\n", "odd.item", "Box#item"],
  ["a table's value for a fold", "#{OPTIONS}def odd = [Box, :odd].inject(OPTIONS[:only])\n", "odd.item", "Box#item"],
  ["a table's value for an enumerator", "#{OPTIONS}def odd = Box.enum_for(OPTIONS[:only], :odd).each { nil }\n", "odd.item", "Box#item"],
  ["a table's value for an alias", "#{OPTIONS}Box.singleton_class.alias_method(:make, OPTIONS[:only])\ndef odd = Box.make(:odd)\n", "odd.item", "Box#item"],
  ["a table's value for a delegator", "require \"forwardable\"\n#{OPTIONS}class Desk\n  extend Forwardable\n  def held = Box\n  def_delegator :held, OPTIONS[:only], :make\nend\ndef odd = Desk.new.make(:odd)\n", "odd.item", "Box#item"],
  ["the values of a table in a splat", "#{OPTIONS}def odd = Box.public_send(*OPTIONS.values, :odd)\n", "odd.item", "Box#item"],
  ["the values of a table, one by one", "#{BOX}def odd = { action: :new }.each_value.map { |name| Box.public_send(name, :odd) }.first\n", "odd.item", "Box#item"],
  ["a local with the value of a table", "#{BOX}def odd\n  table = { action: :new }\n  name = table[:action]\n  Box.public_send(name, :odd)\nend\n", "odd.item", "Box#item"],
  ["the app's own render", "#{BOX}class Desk\n  def render(name, item) = Box.public_send(name, item)\n  def odd = render(:new, :odd)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["the app's own private render", "#{BOX}class Desk\n  def odd = render(:new, :odd)\n\n  private\n\n  def render(name, item) = Box.public_send(name, item)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["the app's own it, by a method object", "#{BOX}class Desk\n  def odd = it(:new).call(:odd)\n\n  private\n\n  def it(name) = Box.method(name)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["the app's own test, by each", "#{BOX}class Desk\n  def odd = test(%i[new]).first\n\n  private\n\n  def test(names) = names.map { |name| Box.public_send(name, :odd) }\nend\n", "Desk.new.odd.item", "Box#item"],
  ["a render that is an alias of send", "#{BOX}class Box\n  class << self\n    alias render public_send\n    def odd = render(:new, :odd)\n  end\nend\n", "Box.odd.item", "Box#item"],
  ["a render that is an alias_method of send", "#{BOX}class Box\n  singleton_class.alias_method :render, :public_send\n  def self.odd = render(:new, :odd)\nend\n", "Box.odd.item", "Box#item"],
  ["a render that hands all on to send", "#{BOX}class Box\n  def self.render(...) = public_send(...)\n  def self.odd = render(:new, :odd)\nend\n", "Box.odd.item", "Box#item"],
  ["a render that hands a rest on to send", "#{BOX}class Box\n  def self.render(*all) = public_send(*all)\n  def self.odd = render(:new, :odd)\nend\n", "Box.odd.item", "Box#item"],
  ["a render that hands all to a method_missing", "#{BOX}class Desk\n  def method_missing(_, *all) = Box.public_send(*all)\n  def respond_to_missing?(*) = true\n  def odd = render(:new, :odd)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["a render that def_delegator makes a send", "require \"forwardable\"\n#{BOX}class Desk\n  extend Forwardable\n  def held = Box\n  def_delegator :held, :public_send, :render\n  def odd = render(:new, :odd)\nend\n", "Desk.new.odd.item", "Box#item"],
  ["a test beside the send", "#{BOX}def odd(name) = (Box.public_send(name, :odd) if name == :new)\n", "odd(:new).item", "Box#item"],
  ["a value beside == that a local keeps", "#{BOX}def odd = Box.public_send((name = :new) == :new && name, :odd)\n", "odd.item", "Box#item"],
  ["an own ==", "#{BOX}class Desk\n  def ==(name) = Box.public_send(name, :odd)\n  def odd = self == :new\nend\n", "Desk.new.odd.item", "Box#item"],
  ["an own === that hands on to send", "#{BOX}class Box\n  class << self\n    def ===(name) = public_send(name, :odd)\n    def odd = self === :new\n  end\nend\n", "Box.odd.item", "Box#item"],
  ["an own == that is an alias of a relay", "#{BOX}class Box\n  class << self\n    alias == public_send\n    def odd = self.==(:new, :odd)\n  end\nend\n", "Box.odd.item", "Box#item"]
].freeze
