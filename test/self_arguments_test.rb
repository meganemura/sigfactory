# frozen_string_literal: true

require_relative "test_helper"

class SelfArgumentsTest < Minitest::Test
  # The class of self at each call in the text, by the name of the method
  # called, where each def of the text is one of a method of Order.
  def types(text, iterators: %w[each])
    tree = Prism.parse(text).value
    owners = {}
    pending = [tree]
    while (node = pending.pop)
      owners[["a.rb", node.location.start_offset]] = node.receiver ? "singleton(::Order)" : "::Order" if node.is_a?(Prism::DefNode)
      pending.concat(node.compact_child_nodes)
    end
    Sigfactory::SelfArguments.of({ "a.rb" => text }, owners, iterators).to_h { |(_, _, name), type| [name, type] }
  end

  def test_self_in_a_def_of_a_class_is_an_object_of_the_class
    assert_equal "::Order", types("class Order\n  def close = Ledger.note(self)\nend\n").fetch("note")
    assert_equal "singleton(::Order)", types("class Order\n  def self.close = Ledger.note(self)\nend\n").fetch("note")
  end

  # A block of each keeps the self around it. Another method, or a lambda,
  # may run the block on another object.
  def test_a_block_keeps_self_only_where_an_iterator_takes_it
    assert_equal "::Order", types("class Order\n  def close\n    lines.each { |line| line.note(self) }\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    lines.run { |line| line.note(self) }\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close = -> { Ledger.note(self) }\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    lines.run { lines.each { |line| line.note(self) } }\n  end\nend\n").fetch("note")
  end

  def test_no_class_is_known_outside_of_a_def_of_a_class
    assert_nil types("class Order\n  after_save -> { Ledger.note(self) }\n  Ledger.keep(self)\nend\n").fetch("note")
    assert_nil types("class Order\n  included do\n    def close = Ledger.note(self)\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    Class.new { attach(self) }\n  end\nend\n").fetch("attach")
  end

  # The document of the checker names a call by its line, so two calls of a
  # name on one line have to say the same.
  def test_two_calls_on_a_line_agree_or_say_nothing
    assert_nil types("class Order\n  def close = (Ledger.note(self); run { Ledger.note(self) })\nend\n").fetch("note")
  end

  def test_the_class_stands_in_the_place_of_each_self
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "note", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: [["self", "self"], ["send", "::Integer"]], keywords: { "by" => "self | nil", "all" => "::Array[self]" }, spread: nil)
    named = Sigfactory::SelfArguments.named(call, "::Order")
    assert_equal [[["self", "::Order"], ["send", "::Integer"]], { "by" => "::Order | nil", "all" => "::Array[self]" }], [named.arguments, named.keywords]
    assert_equal call, Sigfactory::SelfArguments.named(call, nil)
  end
end
