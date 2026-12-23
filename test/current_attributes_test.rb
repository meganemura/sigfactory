# frozen_string_literal: true

require "test_helper"
require "sigfactory/current_attributes"

# The rule on made-up calls: an attribute's reader gives what
# every write of it passes, with nil, and stays untyped where a write may
# come in that the checker does not show.
class CurrentAttributesTest < Minitest::Test
  C = Sigfactory::CurrentAttributes
  P = Sigfactory::Parameters

  def call(name, type, reached:, kind: "typed", receiver: "const", line: 3)
    P::Call.new(path: "app/controllers/sessions_controller.rb", line:, name:, kind:, receiver:, receiver_type: "singleton(::Current)",
                reached:, arguments: [["lvar", type]], keywords: {}, spread: nil)
  end

  def attribute(open: nil) = C::Attribute.new(owner: "::Current", name: "shopper", open:)

  def decide(calls, names = [], attribute: self.attribute) = C.decide([attribute], calls, names, {}).map { [_1.singleton, _1.type, _1.reason] }

  def test_the_reader_gives_every_write_with_nil
    calls = [call("shopper=", "::Customer", reached: ["::Current.shopper="]), call("shopper=", "::Admin", reached: ["::Current#shopper="], receiver: "self")]
    assert_equal [[false, "::Admin | ::Customer | nil", nil], [true, "::Admin | ::Customer | nil", nil]], decide(calls)
  end

  # H11b: an untyped `attributes` whose value is only read cannot hand out
  # the store; one whose value is written into, or escapes, can.
  def test_an_attributes_value_that_is_only_read_closes_the_way_in
    text = <<~RUBY
      class Shelf
        def allowed?(node, name)
          permitted = node&.attributes || []
          permitted.include?(name)
        end

        def fill(node)
          node.attributes[:shopper] = 1
        end

        def hand(node) = keep(node.attributes)
      end
    RUBY
    assert_equal [["app/models/shelf.rb", 3]], C.read_only_lines("app/models/shelf.rb", text)
    typed = call("shopper=", "::Customer", reached: ["::Current.shopper="])
    untyped = P::Call.new(path: "app/models/shelf.rb", line: 3, name: "attributes", kind: "untyped", receiver: "lvar", receiver_type: nil, reached: [], arguments: [], keywords: {}, spread: nil)
    assert_includes decide([typed, untyped]).first.last, "may write attributes by key"
    assert_equal [[false, "::Customer | nil", nil], [true, "::Customer | nil", nil]],
                 C.decide([attribute], [typed, untyped], [], {}, read_only: [["app/models/shelf.rb", 3]]).map { [_1.singleton, _1.type, _1.reason] }
    assert_includes C.decide([attribute], [typed, untyped.with(line: 8)], [], {}, read_only: [["app/models/shelf.rb", 3]]).first.reason, "by key"
  end

  def test_a_way_in_the_checker_does_not_show_keeps_it_untyped
    typed = call("shopper=", "::Customer", reached: ["::Current.shopper="])
    assert_includes decide([typed, call("shopper=", "untyped", reached: [], kind: "untyped", line: 9)]).first.last, "could not resolve the call"
    set = call("set", "::Hash[::Symbol, ::Customer]", reached: ["::Current.set"])
    assert_includes decide([typed, set]).first.last, "by its name"
    assert_equal "::Admin | ::Customer | nil", decide([typed, set.with(arguments: [], keywords: { "shopper" => "::Admin" })]).first[1]
    assert_includes decide([typed, set.with(arguments: [], keywords: { "shopper" => "untyped" })]).first.last, "is untyped"
    assert_equal "::Customer | nil", decide([typed, set.with(arguments: [], keywords: { "seller" => "untyped" })]).first[1]
    elsewhere = set.with(name: "with", receiver_type: nil, reached: [], kind: "untyped")
    assert_includes decide([typed, elsewhere]).first.last, "by its name"
    assert_includes decide([typed, elsewhere.with(arguments: [], keywords: { "shopper" => "::Admin" })]).first.last, "by its name"
    assert_equal "::Customer | nil", decide([typed, elsewhere.with(arguments: [], keywords: { "wait" => "::Integer" })]).first[1]
    assert_includes decide([typed, call("attributes=", "::Hash[::Symbol, ::Customer]", reached: ["::Current.attributes="])]).first.last, "by key"
    assert_includes decide([call("shopper=", "untyped", reached: ["::Current.shopper="])]).first.last, "is untyped"
    named = P::Name.new(path: "lib/tasks/seed.rake", line: 2, owner: nil, name: "shopper=", how: "symbol", passes: nil, around: nil)
    assert_includes decide([typed], [named]).first.last, "something may write it by that name"
    assert_includes decide([typed], attribute: attribute(open: "Current defines shopper= itself")).first.last, "defines shopper= itself"
    assert_includes decide([]).first.last, "no call the checker read writes shopper"
    # A send by a name that is a value, on any receiver, may write it only
    # with one argument: with none, the writer raises before it writes.
    sent = ->(arguments) { P::Call.new(path: "app/models/shelf.rb", line: 4, name: "send", kind: "untyped", receiver: "lvar", receiver_type: nil, reached: [], arguments:, keywords: {}, spread: nil) }
    assert_nil decide([typed, sent.([["lvar", "untyped"]])]).first.last
    assert_includes decide([typed, sent.([["lvar", "untyped"], ["lvar", "::Customer"]])]).first.last, "names its method at run time"
  end

  # A type of the rounds names a mark, and what is written next does not.
  def test_a_value_read_from_another_attribute_is_of_its_class
    marked = call("shopper=", "((::Customer & ::Sigfactory::_CurrentHeld_Current_guest) | nil)", reached: ["::Current.shopper="])
    decided = C.decide([attribute], [marked], [], {}, plain: ->(type) { Sigfactory::Workspace.current_plain(type) })
    assert_equal ["::Customer | nil"], decided.map(&:type).uniq
  end

  def test_what_the_texts_say_of_a_class
    said = lambda do |body|
      C.stated(["class Current < ActiveSupport::CurrentAttributes\n#{body}\nend\n"]).fetch("Current") { return [[], []] }.then { [_1.names.to_a, _1.handing.to_a] }
    end
    assert_equal [%w[shopper visit], []], said.("attribute :shopper, :visit")
    assert_equal [%w[shopper], %w[shopper]], said.("attribute :shopper\ndef shopper=(one)\n  super\n  self.visit = one\nend")
    assert_equal [[], %w[shopper]], said.("def shopper=(one) = super(one)")
    # A default is a value too, and so is what a writer makes of its own.
    ["attribute :shopper, default: 1", "attribute(*NAMES)", "attributes :shopper"].each { |line| assert_empty said.(line).first, line }
    ["def shopper=(one)\n  super(one.to_s)\nend", "def shopper=(one)\n  one = 1\n  super\nend", "def shopper=(one)\n  super\n  super(1)\nend", "def shopper=(one)\n  super if one\nend", "def shopper=(one)\nend",
     "def shopper=(one, two = 1)\n  super(one)\nend", "def self.shopper=(one)\n  super\nend", "def shopper=(one) = super\ndef shopper=(one) = 1"].each { |line| assert_empty said.(line).last, line }
  end
end
