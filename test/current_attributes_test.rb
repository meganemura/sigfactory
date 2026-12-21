# frozen_string_literal: true

require "test_helper"
require "sigfactory/current_attributes"

# The research rule on made-up calls: an attribute's reader gives what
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

  def test_a_different_reader_on_the_same_line_cannot_borrow_a_read
    ["save(attributes)", "save(other.attributes {})", "save(other.attributes(1))", "other.attributes.size"].each do |other|
      assert_empty C.read_only_lines("example.rb", "def f(node); node.attributes.size; #{other}; end"), other
    end
    assert_empty C.read_only_lines("example.rb", "def f(node); node.attributes.size; if")
    assert_equal [["example.rb", 1]], C.read_only_lines("example.rb", "def f(node); node\n  .attributes[:name]; end")
  end

  def test_hash_comparison_can_hand_the_store_to_another_object
    other = Class.new do
      def to_hash = {}
      def ==(store)
        store.clear
        true
      end
    end.new
    store = { shopper: 1 }
    assert store == other
    assert_empty store
    %w[== !=].each do |op|
      assert_empty C.read_only_lines("example.rb", "def f(node, other) = node.attributes #{op} other")
    end
  end

  def test_a_binding_can_observe_a_local_without_a_lexical_read
    [
      "binding.local_variable_get(:h).clear",
      'eval("h.clear")',
      'send(:eval, "h.clear")',
      'other.instance_eval("h.clear")',
      "later { save(binding) }",
      "other.public_send(:binding)"
    ].each do |body|
      assert_empty C.read_only_lines("example.rb", "def f(node); h = node.attributes; #{body}; end"), body
    end
  end

  def test_an_assignment_also_returns_the_live_store
    [
      "store = node.attributes",
      "save(store = node.attributes)",
      "first = second = node.attributes; first.clear",
      "node.attributes.each { |_| nil }[:shopper] = 1",
      "node.attributes.each_pair { |_| nil }.clear",
      "node.attributes.map.with_index",
      "node.attributes.size; save(node.attributes)"
    ].each do |body|
      assert_empty C.read_only_lines("example.rb", "def f(node); #{body}; end"), body
    end
    store = { shopper: 1 }
    assert_same store, store.each { |_| nil }
    assert_same store, store.each_pair { |_| nil }
    assert_equal [["example.rb", 1]], C.read_only_lines("example.rb", "def f(node); h = node.attributes; h.size; end")
  end

  def test_a_way_in_the_checker_does_not_show_keeps_it_untyped
    typed = call("shopper=", "::Customer", reached: ["::Current.shopper="])
    assert_includes decide([typed, call("shopper=", "untyped", reached: [], kind: "untyped", line: 9)]).first.last, "could not resolve the call"
    assert_includes decide([typed, call("set", "::Hash[::Symbol, ::Customer]", reached: ["::Current.set"])]).first.last, "by key"
    assert_includes decide([call("shopper=", "untyped", reached: ["::Current.shopper="])]).first.last, "is untyped"
    named = P::Name.new(path: "lib/tasks/seed.rake", line: 2, owner: nil, name: "shopper=", how: "symbol", passes: nil)
    assert_includes decide([typed], [named]).first.last, "something may write it by that name"
    assert_includes decide([typed], attribute: attribute(open: "Current defines shopper= itself")).first.last, "defines shopper= itself"
    assert_includes decide([]).first.last, "no call the checker read writes shopper"
    # A send by a name that is a value, on any receiver, may write it only
    # with one argument: with none, the writer raises before it writes.
    sent = ->(arguments) { P::Call.new(path: "app/models/shelf.rb", line: 4, name: "send", kind: "untyped", receiver: "lvar", receiver_type: nil, reached: [], arguments:, keywords: {}, spread: nil) }
    assert_nil decide([typed, sent.([["lvar", "untyped"]])]).first.last
    assert_includes decide([typed, sent.([["lvar", "untyped"], ["lvar", "::Customer"]])]).first.last, "names its method at run time"
  end
end
