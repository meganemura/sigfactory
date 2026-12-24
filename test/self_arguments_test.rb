# frozen_string_literal: true

require_relative "test_helper"

class SelfArgumentsTest < Minitest::Test
  # The class of self at each call in the text, by the name of the method
  # called, where each def of the text is one of a method of Order.
  def types(text, iterators: %w[each], **)
    tree = Prism.parse(text).value
    owners = {}
    pending = [tree]
    while (node = pending.pop)
      owners[["a.rb", node.location.start_offset]] = node.receiver ? "singleton(::Order)" : "::Order" if node.is_a?(Prism::DefNode)
      pending.concat(node.compact_child_nodes)
    end
    Sigfactory::SelfArguments.of({ "a.rb" => text }, owners, iterators, **).to_h { |(_, _, name), passed| [name, passed&.type] }
  end

  def test_self_in_a_def_of_a_class_is_an_object_of_the_class
    assert_equal "::Order", types("class Order\n  def close = Ledger.note(self)\nend\n").fetch("note")
    assert_equal "singleton(::Order)", types("class Order\n  def self.close = Ledger.note(self)\nend\n").fetch("note")
  end

  # Ruby binds a method of a module to any object, so a text that makes a
  # method object may carry a module's def to one without the module.
  def test_the_defs_that_a_text_may_carry_to_another_object
    carried = ->(*texts) { Sigfactory::SelfArguments.carried(texts.each_with_index.to_h { |text, i| ["#{i}.rb", text] }) }
    assert_empty carried.("module Part\n  def note = Ledger.note(self)\nend", "request.method == \"GET\"\nform(method: :post)")
    assert_empty carried.("# Runs the method before each call.\nx = 1 # a method of it", "<p>The method runs <%= note %></p><%# the method of it %>")
    assert_nil carried.("<p><%= method(name).call %></p>")
    assert_equal Set["note", "tell!"], carried.("one.method(:note)", "map(&method(\"tell!\"))")
    assert_equal Set["note", "tell"], carried.("one.public_method(:note)", "one.singleton_method(\"tell\")")
    ["one.method(\"no\" \"te\")", "one.method(:\"no\#{\"te\"}\")", "one.public_method(*names)", "one.method(\"no\" + \"te\")", "one.send(:method, :note)", "%i[note].map(&one.public_method(:method))", "one.method(:send)", "names.map(&:method)",
     %(<p>The <%= one.method("no" "te").call %></p>), "one.public_method([:note].first)", "one.method(Part::WORD)"].each { |text| assert_nil carried.(text), text }
    ["Part.instance_method(:note)", "one.method(:note).unbind", "one.method(name)", "one.method name", "one.method(@name)", "refine(String) { import_methods Part }",
     "module Part\n  module_function(*names)\nend", "module Part\n  module_function [:note]\nend", "Part.send(:module_function, :note)",
     "Part.module_eval(\"module_function\")"].each { |text| assert_nil carried.("x = 1", text), text }
  end

  # `module_function` gives the module itself a copy of the defs it is for.
  def test_the_defs_that_module_function_gives_to_the_module
    carried = ->(*texts) { Sigfactory::SelfArguments.carried(texts.each_with_index.to_h { |text, i| ["#{i}.rb", text] }) }
    assert_equal Set["note"], carried.("module Part\n  def note = 1\n  def tell = 2\n  module_function :note\nend")
    assert_equal Set["note", "tell"], carried.("module Part\n  module_function\n\n  def note = 1\n  def tell = 2\nend", "module Other\n  def send_out = 1\nend")
    assert_equal Set["note", "close"], carried.("module Part\n  def note = 1\n  module_function \"note\"\nend", "one.method(:close)")
    assert_nil carried.("module Part\n  module_function def note = 1\nend")
  end

  # The copy of an alias is the def that the alias stands for.
  def test_the_def_that_an_alias_gives_to_module_function
    carried = ->(*texts) { Sigfactory::SelfArguments.carried(texts.each_with_index.to_h { |text, i| ["#{i}.rb", text] }) }
    assert_equal Set["far", "note"], carried.("module Part\n  def note = 1\n  alias far note\n  module_function :far\nend")
    assert_equal Set["far", "near", "note"], carried.("module Part\n  module_function :far\nend", "module Part\n  def note = 1\n  alias_method :near, :note\n  alias_method \"far\", :near\nend")
    assert_equal Set["note"], carried.("module Part\n  def note = 1\n  alias far tell\n  module_function :note\nend")
    ["Part.alias_method(name, :note)", "Part.send(:alias_method, :far, :note)", "Part.module_eval(\"alias far note\")", "alias_method(*pair)"].each do |text|
      assert_nil carried.("module Part\n  module_function :far\nend", text), text
    end
  end

  # A block of each keeps the self around it. Another method, or a lambda,
  # may run the block on another object.
  def test_a_block_keeps_self_only_where_an_iterator_takes_it
    assert_equal "::Order", types("class Order\n  def close\n    lines.each { |line| line.note(self) }\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    lines.run { |line| line.note(self) }\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close = -> { Ledger.note(self) }\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    lines.run { lines.each { |line| line.note(self) } }\n  end\nend\n").fetch("note")
  end

  # A builder that answers any name may run the block on itself, so the call
  # of the iterator has to reach a method of Ruby or Rails.
  def test_an_iterator_keeps_self_only_where_the_checker_reached_it
    owners = { ["a.rb", 12] => "::Order" }
    passed = Sigfactory::SelfArguments.of({ "a.rb" => "class Order;def close = lines.each { note(self) };end" }, owners, %w[each]).fetch(["a.rb", 1, "note"])
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "each", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Array#each"], arguments: [], keywords: {}, spread: nil)
    type = ->(*calls, own: Set.new) { Sigfactory::SelfArguments.type(passed, "a.rb", Sigfactory::SelfArguments.kept(calls, %w[each], own)) }
    assert_equal "::Order", type.(call)
    assert_equal "::Order", type.(call.with(reached: ["::Order::Relation#each"]), own: Set["Order"])
    assert_nil type.(call.with(kind: "untyped", reached: []))
    assert_nil type.(call.with(reached: ["::Nokogiri::XML::Builder#each"]))
    assert_nil type.(call, call.with(kind: "untyped", reached: []))
    assert_nil type.()
  end

  def test_a_default_value_reads_the_self_of_its_method
    assert_equal "::Order", types("class Order\n  def close(by = Ledger.note(self)) = by\nend\n").fetch("note")
    text = "class Order\n  def close(o) = (def o.shut(n = Ledger.note(self)) = n; Ledger.note(self))\nend\n"
    assert_nil types(text).fetch("note")
  end

  def test_no_class_is_known_outside_of_a_def_of_a_class
    assert_nil types("class Order\n  after_save -> { Ledger.note(self) }\n  Ledger.keep(self)\nend\n").fetch("note")
    assert_nil types("class Order\n  included do\n    def close = Ledger.note(self)\n  end\nend\n").fetch("note")
    assert_nil types("class Order\n  def close\n    Class.new { attach(self) }\n  end\nend\n").fetch("attach")
  end

  # Rails runs a callback's lambda, its block, and its conditions on the
  # object that the callback is about.
  def test_a_callback_runs_on_an_object_of_the_class
    note = ->(line, **options) { types("class Shop::Order\n  #{line}\nend\n", classes: Set["Shop::Order"], macros: { "after_save" => true, "validates" => false }, **options)["note"] }
    ["after_save -> { note(self) }", "after_save { note(self) }", "after_save :close, if: -> { note(self) }", "after_save(->(order) { note(self) }, unless: :closed?)",
     "validates :name, presence: true, if: -> { note(self) }", "after_save -> { lines.each { note(self) } }"].each { assert_equal "::Shop::Order", note.(_1), _1 }
    ["after_save -> { run { note(self) } }", "after_save on: -> { note(self) }", "after_save note(self)", "other -> { note(self) }", "validates -> { note(self) }",
     "Audit.after_save -> { note(self) }", "class << self\n    after_save -> { note(self) }\n  end", "def self.run = after_save(-> { note(self) })",
     "included { after_save -> { note(self) } }", "module Part\n    after_save -> { note(self) }\n  end"].each { assert_nil note.(_1), _1 }
    assert_nil note.("after_save -> { note(self) }", classes: Set.new)
    assert_equal "::Shop::Order", types("module Shop\n  class Order\n    after_save -> { note(self) }\n  end\nend\n", classes: Set["Shop::Order"], macros: { "after_save" => true })["note"]
  end

  # A text that defines what a callback runs through, or names the lists that
  # hold the lambdas, may run one on another object.
  def test_the_app_may_run_the_callbacks_itself
    stand = ->(text, *defined) { Sigfactory::SelfArguments.callbacks_stand?({ "a.rb" => text }) { defined.include?(_1) } }
    assert stand.("order.run_callbacks(:save) { keep }")
    assert stand.("def after_callbacks = 1")
    refute stand.("", :set_callback)
    refute stand.("", :instance_exec)
    ["_save_callbacks.each { }", "__callbacks[:save]", "get_callbacks(:save)", 'send("_#{event}_callbacks")', "public_send(:_save_callbacks)"].each { refute stand.(_1), _1 }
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

  def test_a_new_on_self_builds_the_class_of_self
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "new", kind: "error", receiver: nil, receiver_type: nil, reached: [], arguments: [], keywords: {}, spread: "a keyword splat")
    built = ->(call, type = "singleton(::Order)") { Sigfactory::SelfArguments.building(call, type).receiver_type }
    assert_equal "singleton(::Order)", built.(call)
    assert_equal "singleton(::Order)", built.(call.with(receiver: "self"))
    assert_nil built.(call, nil)
    [call.with(kind: "typed"), call.with(receiver: "lvar"), call.with(name: "note")].each { assert_nil built.(_1) }
  end
end
