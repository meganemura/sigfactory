# frozen_string_literal: true

require "test_helper"

# The values that may be an object of a class no text names, and the ones that
# are shown to be something else.
class MadeObjectsTest < Minitest::Test
  # Whether the receiver of `show` in the first text may be one.
  def made?(text, more = "")
    texts = { "a.rb" => text, "b.rb" => more }
    nodes = [Sigfactory::Trees.of(text).value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    call = nodes.find { _1.is_a?(Prism::CallNode) && _1.name == :show }
    Sigfactory::MadeObjects.new(texts).made?("a.rb", call.receiver)
  end

  def test_an_object_of_a_class_that_a_value_chooses
    [
      "def open(kind) = kind.new.show",
      "def open(kind)\n  one = kind.new\n  one.ready!\n  one.show\nend",
      "def open(kind) = kind.allocate.show",
      "def open(kind) = kind.send(:new).show",
      "def open(kind) = kind.new(*[]).show",
      "def open(kind)\n  @one ||= kind.new\n  @one.show\nend",
      "def open(kind)\n  a, one = 1, kind.new\n  one.show\nend",
      "def open(kind) = kind.new.then { |one| one.show }",
      "def open(kind) = kind.new.then { it.show }",
      "def open(kind) = kind.new.tap { _1.show }",
      "def open(kinds) = kinds.map(&:new).each { |one| one.show }",
      "def open(kinds)\n  list = []\n  kinds.each { |kind| list << kind.new }\n  list.first.show\nend",
      "def open(name) = name.constantize.new.show"
    ].each { |text| assert made?(text), text }
  end

  def test_an_object_that_another_text_makes
    [
      ["def run = maker.show", "def maker = KINDS.first.new"],
      ["def run(one) = one.show", "run(kind.new)"],
      ["def run(one:) = one.show", "run(one: kind.new)"],
      ["def run = @one.show", "@one = kind.new"],
      ["def run = holder.one.show", "def keep(kind) = @one = kind.new"],
      ["def run = holder.one.show", "holder.one = kind.new"],
      ["def run = ONE.show", "ONE = kind.new"],
      ["def initialize(one) = one.show", "Runner.new(kind.new)"],
      ["def run = each_one { |one| one.show }", "def each_one = yield(kind.new)"],
      ["def run(one) = one.show", "public_send(:run, kind.new)"]
    ].each { |text, more| assert made?(text, more), text }
  end

  def test_what_is_shown_to_be_something_else
    [
      ["def run(item) = item.show", "run(Item.new)"],
      ["def run(item) = item.show", "def other(kind) = item = kind.new"],
      ["def run(item) = item.show", "def other(kind) = keep(kind.new)"],
      ["def run(kind) = kind.new(title: 1).show", ""],
      ["def run(items) = items.each { |item| item.show }", "kind.new"]
    ].each { |text, more| refute made?(text, more), text }
  end
end
