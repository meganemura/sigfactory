# frozen_string_literal: true

require "test_helper"
require "sigfactory/parameters"
require "hegel"

# Parameters decides each parameter of a private method or an initialize
# from the calls the checker reached and the names in the checked text,
# with no checker, no file, and no Rails. Each way a call may reach the
# method without the checker saying so leaves every parameter untyped,
# with the place as the reason.
class ParametersTest < Minitest::Test
  include Hegel::Syntax::Methods
  P = Sigfactory::Parameters
  F = Sigfactory::Facts
  PATH = "app/models/crate.rb"

  def parameter(kind, name) = F::Parameter.new(kind: kind, name: name)

  def method(name = "stow", parameters = [parameter("req", "item")], open: nil, owner: "::Crate", callers: ["::Crate"])
    P::Method.new(owner: owner, name: name, parameters: parameters, callers: callers, open: open)
  end

  def call(name = "stow", arguments = [["int", "::Integer"]], line: 3, kind: "typed", reached: ["::Crate##{name}"], receiver: nil,
           receiver_type: nil, keywords: {}, spread: nil)
    P::Call.new(path: PATH, line: line, name: name, kind: kind, receiver: receiver, receiver_type: receiver_type, reached: reached,
                arguments: arguments, keywords: keywords, spread: spread)
  end

  def decide(method, calls, names = []) = P.decide([method], calls, names).to_h { [_1.parameter, _1.type || _1.reason] }

  def names(text) = P.names_in(PATH, text)

  # `define_method("#{field}_x") { send(field) }` in a method of a class makes
  # a method of that class's objects, so the send reaches those alone.
  def test_a_macro_of_a_class_sends_to_its_own_objects
    sends = ->(text) { names(text).select { _1.name.nil? && %w[dynamic loose builder].include?(_1.how) }.map { [_1.how, _1.owner] } }
    made = ->(head, list = "fields") { "#{head}\n    #{list}.each { |field| define_method(\"\#{field}_x\") { |*all| self.send(field, *all) } }\n  end\nend\n" }

    assert_equal [["dynamic", "::Crate"]], sends.(made.("class Crate\n  def self.priced(*fields)"))
    assert_equal [["dynamic", "::Priced::ClassMethods"], ["dynamic", "::Priced"]], sends.("#{made.("module Priced\n  extend ActiveSupport::Concern\n  class_methods do\n  def priced(*fields)")}end\n")
    assert_equal [["dynamic", "::Priced::ClassMethods"], ["dynamic", "::Priced"]], sends.("#{made.("module Priced\n  module ClassMethods\n  def priced(*fields)")}end\n")
    assert_equal [["dynamic", "::Crate"]], sends.("class Crate\n  %i[a b].each { |field| define_method(\"\#{field}_x\") { send(field, 1) } }\nend\n")
    # Another list, another receiver, a lambda, or a rest that is written again
    # may run the block on anything.
    [made.("class Crate\n  def self.priced(fields)"), made.("class Crate\n  def self.priced(*fields)", "Fields.new(fields)"), made.("class Crate\n  def self.priced(*fields)\n    fields = Fields.new"),
     made.("class Crate\n  def self.priced(*fields)").sub("define_method", "Shelf.define_method"), made.("class Crate\n  def self.priced(*fields)").sub("{ |*all| self", "{ |*all| lambda { self").sub("*all) }", "*all) } }")].each do |text|
      assert_includes sends.(text).map(&:first), "loose", text
    end
  end

  # A module that code gives to a class while the app runs may be on any object.
  def test_a_send_in_a_module_that_code_mixes_in_counts_anywhere
    found = names("module Kit\n  def go(name) = send(name, 1)\nend\nclass Shelf\n  def go(name) = send(name, 1)\nend\n")
    owners = ->(unseen) { P.held_by_anyone(found, unseen).select { _1.name.nil? && _1.how == "dynamic" }.map(&:owner) }
    assert_equal %w[::Kit ::Shelf], owners.(->(_) { false })
    assert_equal %w[::Object ::Shelf], owners.(->(name) { name == "Kit" })
    assert_match(/names the method it calls at run time/, decide(method, [call], P.held_by_anyone(found, ->(name) { name == "Kit" })).fetch("item"))
    assert_equal "::Integer", decide(method, [call], found).fetch("item")
  end

  # A test case runs a method by its name with no argument.
  def test_a_run_with_no_argument_leaves_each_value_to_its_default
    asked = call("stow", [["a", "::Integer"]], keywords: { "c" => "::Symbol" })
    found = method("stow", [parameter("opt", "b"), parameter("key", "c")]).with(unasked: "CrateTest")
    left = "CrateTest may run it with no argument, which leaves it to its default, so sigfactory leaves it untyped"

    assert_equal({ "b" => left, "c" => left }, decide(found, [asked]))
    known = P.decide([found], [asked], [], defaults: { ["::Crate", "stow", "b"] => "nil" }).to_h { [_1.parameter, _1.type || _1.reason] }
    assert_equal({ "b" => "::Integer | nil", "c" => left }, known)
    needed = found.with(parameters: [parameter("req", "b"), parameter("keyreq", "c")])
    assert_equal({ "b" => "::Integer", "c" => "::Symbol" }, decide(needed, [asked]))
  end

  # Rails calls an object given to a callback, and an attribute's method, by a
  # name that it makes, with a value that no text shows.
  def test_the_names_that_rails_makes_of_a_macro
    names = ->(code) { P.names_in(PATH, "class Order\n  #{code}\nend\n").select { _1.how == "made" }.map(&:name) }
    assert_equal ["before_ship"], names.("before_ship STAMP")
    assert_equal ["after_ship"], names.("after_ship Stamp.new, if: :paid?")
    assert_empty names.("before_ship :stamp, if: :paid?")
    assert_equal ["before_ship"], names.("Order.before_ship(STAMP)")
    assert_equal ["before_ship"], names.("set_callback :ship, :before, STAMP")
    assert_equal [nil], names.("set_callback name, :before, STAMP")
    assert_empty names.("set_callback :ship, :before, :stamp")
    assert_equal %w[attribute_was _wasattribute _wasattribute_was], names.("attribute_method_suffix \"_was\"")
    assert_includes names.("attribute_method_affix prefix: \"reset_\", suffix: \"!\""), "reset_attribute!"
    assert_equal [nil], names.("attribute_method_prefix(*PREFIXES)")
  end

  # The checkers name no declaration for a read of a tuple or a record.
  def test_a_read_of_a_tuple_or_a_record_reaches_the_method_of_array_or_hash
    assert_equal ["::Array#first"], P.answered([], "first", "[::Integer, ::String]")
    assert_equal ["::Array#first"], P.answered([], "first", "([::Integer, ::String] | nil)")
    assert_equal ["::Hash#fetch"], P.answered([], "fetch", "{ id: ::Integer }")
    assert_equal ["::Crate#first"], P.answered(["::Crate#first"], "first", "[::Integer, ::String]")
    assert_empty P.answered([], "first", "::Crate")
    assert_empty P.answered([], "first", nil)
  end

  # `1 + crate` runs a private coerce, and no text shows it.
  def test_a_name_ruby_itself_calls_leaves_every_parameter_untyped
    assert_equal({ "item" => "Ruby itself may call a method named coerce, private or not, so sigfactory leaves its parameters untyped" },
                 decide(method("coerce"), [call("coerce")]))
  end

  def test_a_parameter_gets_the_union_of_what_every_call_passes
    calls = [call, call("stow", [["str", "::String"]], line: 4), call("stow", [["nil", "nil"]], line: 5)]
    assert_equal({ "item" => "::Integer | ::String | nil" }, decide(method, calls))
    assert_equal({ "item" => "::Integer" }, decide(method, [call, call(line: 9)]), "no call passes nil, so no nil")
  end

  def test_initialize_takes_the_calls_of_new
    found = method("initialize", [parameter("req", "base"), parameter("key", "step")])
    calls = [call("new", [["int", "::Integer"]], reached: ["::Crate.new"], receiver: "const", keywords: { "step" => "::Float" })]
    assert_equal({ "base" => "::Integer", "step" => "::Float" }, decide(found, calls))
  end

  def test_positional_arguments_fill_required_ones_first_then_optional_ones_in_order
    found = method("stow", [parameter("req", "a"), parameter("opt", "b"), parameter("opt", "c"), parameter("req", "d")])
    calls = [call("stow", [["int", "::Integer"], ["str", "::String"], ["sym", "::Symbol"], ["float", "::Float"]])]
    assert_equal({ "a" => "::Integer", "b" => "::String", "c" => "::Symbol", "d" => "::Float" }, decide(found, calls))
    calls << call("stow", [["int", "::Integer"], ["str", "::String"], ["float", "::Float"]], line: 7)
    assert_equal "the call at app/models/crate.rb:7 leaves it to its default, so sigfactory leaves it untyped", decide(found, calls).fetch("c")
    assert_equal "::Float", decide(found, calls).fetch("d")
  end

  def test_a_rest_takes_what_is_left
    found = method("stow", [parameter("req", "a"), parameter("rest", "more"), parameter("req", "z")])
    calls = [call("stow", [["int", "::Integer"], ["str", "::String"], ["str", "::String"], ["sym", "::Symbol"]])]
    assert_equal({ "a" => "::Integer", "more" => "::String", "z" => "::Symbol" }, decide(found, calls))
    calls << call("stow", [["int", "::Integer"], ["sym", "::Symbol"]], line: 5)
    assert_equal "::String", decide(found, calls).fetch("more")
    calls << call("stow", [["int", "::Integer"], ["int", "::Integer"], ["sym", "::Symbol"]], line: 6)
    # A body may read each by its place, so no type of them together is given.
    assert_equal "its calls pass values of several classes (::Integer | ::String), and each may have its own place, so sigfactory leaves it untyped", decide(found, calls).fetch("more")
    calls << call("stow", [["int", "::Integer"], ["int", "::Integer"], ["lvar", "untyped"], ["sym", "::Symbol"]], line: 7)
    assert_equal "the value passed at app/models/crate.rb:7 is untyped, so sigfactory leaves it untyped", decide(found, calls).fetch("more")
  end

  def test_a_keyword_rest_takes_the_keywords_with_no_name
    found = method("stow", [parameter("key", "size"), parameter("keyrest", "**")])
    calls = [call("stow", [], keywords: { "size" => "::Integer", "tag" => "::String", "note" => "nil" })]
    assert_equal({ "size" => "::Integer", "**" => "its calls pass values of several classes (::String | nil), and each may have its own place, so sigfactory leaves it untyped" }, decide(found, calls))
    alike = [call("stow", [], keywords: { "size" => "::Integer", "tag" => "::String", "note" => "::String" })]
    assert_equal "::String", decide(found, alike).fetch("**")
    spread = [*calls, call("stow", [], keywords: { "tag" => "::String" }, spread: "a keyword splat", line: 9)]
    assert_match(/the call at app\/models\/crate.rb:9 passes a keyword splat/, decide(found, spread).fetch("**"))
  end

  def test_a_rest_of_lists_has_no_type
    found = method("stow", [parameter("rest", "more")])
    ["::Array[::String]", "[::Integer]", "::String | [::Integer]", "{ a: ::Integer }", "::Hash[::Symbol, ::String] | nil"].each do |type|
      assert_match(/a list or a hash/, decide(found, [call("stow", [["send", type]])]).fetch("more"), type)
    end
  end

  def test_a_rest_that_no_call_fills_has_no_type
    found = method("stow", [parameter("req", "a"), parameter("rest", "more")])
    assert_equal({ "a" => "::Integer", "more" => "no call that sigfactory reads passes a value to it, so sigfactory leaves it untyped" }, decide(found, [call]))
  end

  # The type speaks of what the calls pass, which a body that changes the
  # list no longer reads.
  def test_a_rest_that_the_body_may_change_has_no_type
    found = method("stow", [parameter("req", "a"), parameter("rest", "more")]).with(unfollowed: { "rest" => "the body changes it" })
    assert_equal({ "a" => "::Integer", "more" => "the body changes it, so sigfactory leaves it untyped" }, decide(found, [call("stow", [["int", "::Integer"], ["str", "::String"]])]))
  end

  def test_each_parameter_is_decided_alone
    found = method("stow", [parameter("req", "a"), parameter("req", "b")])
    calls = [call("stow", [["int", "::Integer"], ["lvar", "untyped"]])]
    assert_equal({ "a" => "::Integer", "b" => "the value passed at app/models/crate.rb:3 is untyped, so sigfactory leaves it untyped" }, decide(found, calls))
  end

  def test_a_value_that_means_another_type_in_each_class_is_not_written
    assert_equal({ "item" => "the value passed at app/models/crate.rb:3 is self, which sigfactory does not write as a type, so sigfactory leaves it untyped" },
                 decide(method, [call("stow", [["self", "self"]])]))
  end

  def test_a_spread_call_leaves_every_parameter_untyped
    reason = "the call at app/models/crate.rb:3 passes a splat, which sigfactory does not match to parameters, so sigfactory leaves it untyped"
    assert_equal({ "item" => reason }, decide(method, [call("stow", [], spread: "a splat")]))
  end

  # Ruby hands the keywords to a method that names none as one hash.
  def test_keywords_fill_the_place_of_a_hash
    call = call("stow", [["int", "::Integer"]], keywords: { "size" => "::Integer" })
    hash = "the value passed at app/models/crate.rb:3 is a list or a hash, which the body may change, so sigfactory leaves it untyped"
    assert_equal({ "a" => "::Integer", "options" => "::Hash[untyped, untyped]" }, decide(method("stow", [parameter("req", "a"), parameter("opt", "options")]), [call]))
    assert_equal({ "a" => "::Integer", "more" => hash }, decide(method("stow", [parameter("req", "a"), parameter("rest", "more")]), [call]))
    assert_match(/do not match its parameters/, decide(method("stow", [parameter("req", "a")]), [call]).fetch("a"))
    assert_match(/do not match its parameters/, decide(method("stow", [parameter("req", "a"), parameter("key", "tag")]), [call]).fetch("a"))
  end

  # A list or a hash written at the call is one, whatever stands in it, and
  # the checker reads an element of two lists by the types of both.
  def test_a_literal_with_untyped_elements_keeps_its_class
    given = ->(*types) { decide(method, types.each_with_index.map { |argument, at| call("stow", [argument], line: at + 3) }).fetch("item") }
    assert_equal "::Array[untyped]", given.(["array", "untyped"])
    assert_equal "::Hash[untyped, untyped]", given.(["hash", "untyped"], ["hash", "::Hash[::Symbol, ::Integer]"])
    assert_equal "::Array[untyped] | ::Hash[::Symbol, ::Integer] | nil", given.(["lvar", "::Array[::Integer] | nil"], ["array", "untyped"], ["hash", "::Hash[::Symbol, ::Integer]"])
    assert_match(/crate.rb:3 is untyped/, given.(["lvar", "untyped"], ["array", "untyped"]))
  end

  def test_arguments_that_do_not_fit_leave_every_parameter_untyped
    reason = "the arguments of the call at app/models/crate.rb:3 do not match its parameters, so sigfactory leaves it untyped"
    assert_equal({ "item" => reason }, decide(method, [call("stow", [["int", "::Integer"], ["int", "::Integer"]])]))
    found = method("stow", [parameter("keyreq", "size")])
    assert_equal({ "size" => reason }, decide(found, [call("stow", [])]))
    assert_equal({ "size" => reason }, decide(found, [call("stow", [], keywords: { "size" => "::Integer", "other" => "::Integer" })]))
  end

  def test_a_block_gets_no_decision
    found = method("stow", [parameter("block", "blk")])
    assert_empty P.decide([found], [call], [])
  end

  def test_a_method_open_from_the_start_leaves_every_parameter_untyped
    assert_equal({ "item" => "it overrides ::Box#stow, so sigfactory leaves its parameters untyped" },
                 decide(method(open: "it overrides ::Box#stow, so sigfactory leaves its parameters untyped"), [call]))
  end

  def test_no_call_leaves_it_untyped
    assert_equal({ "item" => "no call the checker read reaches it, so sigfactory leaves its parameters untyped" }, decide(method, []))
  end

  def test_a_symbol_or_a_string_of_the_name_opens_it
    symbol = P::Name.new(path: PATH, line: 2, owner: "::Other", name: "stow", how: "symbol", passes: nil, around: [])
    assert_equal({ "item" => ":stow at app/models/crate.rb:2 names it, and something may call it by that name, so sigfactory leaves its parameters untyped" },
                 decide(method, [call], [symbol]))
    string = symbol.with(how: "string")
    assert_equal({ "item" => "\"stow\" at app/models/crate.rb:2 names it, and something may call it by that name, so sigfactory leaves its parameters untyped" },
                 decide(method, [call], [string]))
  end

  # `new` runs initialize, so its name opens that too. The string is the value
  # of many a hash and comparison, so it counts only where a call may run it.
  def test_the_name_of_new_opens_initialize
    built = method("initialize")
    calls = [call("new", reached: ["::Crate.new"], receiver: "const", receiver_type: "singleton(::Crate)")]
    names = ->(line) { P.names_in(PATH, line, data: true) }
    assert_equal({ "item" => "::Integer" }, decide(built, calls))
    ['Crate.send(:new, "x")', 'Crate.send("new", "x")', "Crate.method(:new)", "kinds.map(&:new)", '["x"].inject(Crate, "new")', 'delegate "new", to: Crate'].each do |line|
      assert_match(/\A(?::new|"new") at .* names it/, decide(built, calls, names.(line)).fetch("item"), line)
    end
    ['user.state == "new"', 'create(state: "new")', "render :new", "before_action :load, only: :new", 'test "new" do; end', "trait(:new) { state { 1 } }", 'user.authenticate("new")'].each do |line|
      assert_equal({ "item" => "::Integer" }, decide(built, calls, Sigfactory::DataNames.settled(names.(line), [])), line)
    end
    assert_equal({ "item" => "::Integer" }, decide(method, [call], names.("Crate.send(:new)")))
  end

  def test_a_send_by_a_name_that_is_no_literal_opens_the_private_methods_of_its_class_and_no_other
    dynamic = P::Name.new(path: PATH, line: 8, owner: "::Crate", name: nil, how: "dynamic", passes: nil, around: [])
    assert_equal({ "item" => "a call at app/models/crate.rb:8 names the method it calls at run time, so sigfactory leaves its parameters untyped" },
                 decide(method, [call], [dynamic]))
    assert_equal({ "item" => "::Integer" }, decide(method, [call], [dynamic.with(owner: "::Shelf")]))
  end

  def test_a_send_on_a_receiver_that_may_be_one_of_its_classes_opens_it
    sent = call("send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 6, reached: ["::BasicObject#__send__"], receiver: "lvar", receiver_type: "::Crate | nil")
    reason = "a call of send at app/models/crate.rb:6 on a receiver that may be any object names its method at run time, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => reason }, decide(method, [call, sent]))
    assert_equal({ "item" => reason }, decide(method, [call, sent.with(kind: "untyped", reached: [])]))
    assert_equal({ "item" => "::Integer" }, decide(method, [call, sent.with(receiver_type: "::Shelf")]))
    assert_equal({ "item" => "::Integer" }, decide(method, [call, sent.with(arguments: [["sym", "::Symbol"], ["int", "::Integer"]])]), "a literal name is read from the text")
  end

  # A def in a module, a singleton, or a class made at run time may stand
  # in front of the method, and its super hands over what it likes. A def
  # of a named class overrides only what the hierarchy says.
  def test_a_super_from_a_body_no_class_names_opens_it
    opened = lambda do |name, line, text|
      reason = "the super at app/models/crate.rb:#{line} may hand it other values, so sigfactory leaves its parameters untyped"
      calls = name == "stow" ? [call] : [call("new", [["int", "::Integer"]], reached: ["::Crate.new"], receiver: "const")]
      found = decide(method(name), calls, P.names_in(PATH, text))
      { "item" => reason } == found || ({ "item" => "::Integer" } == found ? false : flunk(found.inspect))
    end
    %w[stow initialize].each do |name|
      ["module Loud\n  def #{name}(x) = super(5)\nend", "module Loud\n  def #{name}(x) = super\nend", "class Case < pick(Crate)\n  def #{name}(x) = super(5)\nend",
       "Class.new(Crate) do\n  def #{name}(x) = super(5)\nend", "class << crate\n  def #{name}(x) = [1].each { super(_1) }\nend",
       "class Other\n  def crate.#{name}(x) = super(5)\nend", "class Case < Crate\n  define_method(name) { |x| super(5) }\nend"].each do |text|
        assert opened.(name, 2, text), text
      end
      ["module Loud\n  def size(x) = super(5)\nend", "class Other < Crate\n  def #{name}(x) = super(5)\nend", "class Other\n  def #{name}(x) = [1].each { super(_1) }\nend",
       "class Other < Data.define(:x)\n  def #{name}(x) = super\nend", "Other = Struct.new(:x) do\n  def #{name}(x) = super\nend"].each do |text|
        refute opened.(name, 2, text), text
      end
    end
  end

  # What define_method makes in a class body has the classes above that one
  # behind it, whatever name it gives.
  def test_a_super_in_a_define_method_of_a_class_opens_the_methods_above_it
    crate = method(callers: ["::Crate", "::Case"])
    others = P::Method.new(owner: "::Other", name: "way", parameters: [], callers: ["::Other"], open: nil)
    typed = lambda do |text|
      P.decide([crate, others], [call], P.names_in(PATH, text)).find { _1.owner == "::Crate" }.type == "::Integer"
    end
    lines = ["define_method(way) { |x| super(5) }", "define_method(way) { |x| keep { super(5) } }", "WAYS.each { |way| define_method(way) { |x| super(5) } }",
             "WAYS.each { |way| class_eval { define_method(way) { |x| super(5) } } }", "WAYS.each { |way| class_eval { def stow(x) = super(5) } }"]
    lines.each do |line|
      assert typed.("class Other\n  #{line}\nend"), line
      refute typed.("class Case\n  #{line}\nend"), line
      refute typed.("class Unknown\n  #{line}\nend"), line
      refute typed.("module Other\n  #{line}\nend"), line
      refute typed.("class Other\n  #{line}\nend\ndef each(&b) = instance_exec(&b)"), line
    end
    ["hook { define_method(way) { |x| super(5) } }", "Crate.define_method(way) { |x| super(5) }", "Crate.class_eval { define_method(way) { |x| super(5) } }",
     "define_singleton_method(way) { |x| super(5) }", "class << self\n    define_method(way) { |x| super(5) }\n  end", "def self.go = define_method(way) { |x| super(5) }",
     "def go = self.class.define_method(way) { |x| super(5) }"].each { |line| refute typed.("class Other\n  #{line}\nend"), line }
  end

  # RSpec makes a method of the name out of the block of a `let`, so a super
  # in it runs one of that name.
  def test_a_super_in_a_let_opens_the_methods_of_its_name
    typed = ->(text) { P.decide([method], [call], P.names_in(PATH, text)).first.type == "::Integer" }
    lines = ["let(:order) { super().merge(size: 1) }", "let :order do\n    one = super()\n    one\n  end", "let!(\"order\") { super() }", "subject(:order) { super() }", "subject { super() }", "let(:order) { [1].map { super() } }"]
    lines.each do |line|
      assert typed.("describe Crate do\n  #{line}\nend"), line
      refute typed.("def self.let(name, &block) = define_method(:stow, &block)\ndescribe Crate do\n  #{line}\nend"), line
      refute typed.("alias let hold\ndescribe Crate do\n  #{line}\nend"), line
    end
    ["let(:stow) { super(5) }", "let(name) { super(5) }", "let(\"st\#{name}\") { super(5) }", "let(*names) { super(5) }", "box.let(:order) { super(5) }", "hold(:order) { super(5) }",
     "subject(:stow) { super(5) }"].each { |line| refute typed.("describe Crate do\n  #{line}\nend"), line }
  end

  # The super of a class's own `new` builds that class or one below it.
  def test_a_super_in_a_new_of_a_class_opens_the_initialize_of_that_class
    built = [call("new", [["int", "::Integer"]], reached: ["::Crate.new"], receiver: "const")]
    typed = ->(text, above = []) { decide(method("initialize").with(above:), built, P.names_in(PATH, text)) == { "item" => "::Integer" } }
    own = ["class Shelf\n  class << self\n    def new(x) = KEPT[x] ||= super(x.to_s)\n  end\nend", "class Shelf\n  def self.new(x) = super(x.to_s)\nend", "module Store\n  class Shelf\n    def self.new(...) = super\n  end\nend"]
    own.each do |text|
      assert typed.(text), text
      refute typed.(text.gsub("Shelf", "Crate").delete_prefix("module Store\n")), text unless text.start_with?("module")
      refute typed.(text, [text.start_with?("module") ? "::Store::Shelf" : "::Shelf"]), text
    end
    ["module Shelf\n  def self.new(x) = super(5)\nend", "module Shelf\n  def new(x) = super(5)\nend", "module Shelf\n  class << self\n    def new(x) = super(5)\n  end\nend",
     "class Shelf\n  class << Crate\n    def new(x) = super(5)\n  end\nend", "class Shelf\n  def Crate.new(x) = super(5)\nend", "class Shelf\n  def self.new(x) = [1].each { super(5) }\nend",
     "class Shelf\n  def self.make\n    def self.new(x) = super(5)\n  end\nend", "class Shelf\n  Crate.class_eval do\n    def self.new(x) = super(5)\n  end\nend", "module Store\n  class ::Crate\n    def self.new(x) = super(5)\n  end\nend",
     "module Store\n  class Shelf::Crate\n    def self.new(x) = super(5)\n  end\nend", "class Shelf\n  class << self\n    define_method(:new) { |x| super(5) }\n  end\nend"].each { |text| refute typed.(text), text }
  end

  # Ruby runs a def in front of `new` before initialize, and names the def
  # of a class method without its self. So does a public method's.
  def test_a_super_in_front_of_new_a_class_method_or_a_public_method_opens_it
    front = ->(name) { P.names_in(PATH, "Crate.singleton_class.prepend(Module.new { def #{name}(x) = super(x.to_s) })") }
    why = "the super at app/models/crate.rb:1 may hand it other values, so sigfactory leaves its parameters untyped"
    built = [call("new", [["int", "::Integer"]], reached: ["::Crate.new"], receiver: "const")]
    assert_equal({ "item" => why }, decide(method("initialize"), built, front.("new")))
    assert_equal({ "item" => "::Integer" }, decide(method("initialize"), built, front.("build")))
    ["self.pack", "pack"].each do |name|
      target = name == "pack" ? "::Crate#pack" : "::Crate.pack"
      opened = ->(names) { P.public_opening(method(name), { "pack" => [call("pack", reached: [target])] }, [], P::Names.new(names)) }
      assert_equal why, opened.(front.("pack")), name
      assert_nil opened.(front.("stow")), name
    end
  end

  # A computed send runs on the object of the code around it: any object in
  # a method of Object or in a block, an instance in what it inherits.
  def test_a_computed_send_in_code_an_instance_runs_opens_it
    found = method.with(above: ["::Base"])
    reason = { "item" => "a call at app/models/crate.rb:2 names the method it calls at run time, so sigfactory leaves its parameters untyped" }
    names = ->(head, line) { P.names_in(PATH, "#{head}\n  #{line}\nend") }
    ["class Object", "module Kernel", "class Base", "class Crate", "begin"].each { |head| assert_equal reason, decide(found, [call], names.(head, "def run(n) = send(n, 5)")), head }
    assert_equal reason, decide(found, [call], names.("class Other", "def run(c, n) = c.instance_eval { send(n, 5) }"))
    ["def run(n) = send(n, 5)", "def run(n) = [1].each { send(n, _1) }", "def run(c, n) = c.instance_eval { public_send(n, 5) }"].each do |line|
      assert_equal({ "item" => "::Integer" }, decide(found, [call], names.("class Other", line)), line)
    end
  end

  # `request.method` asks a request for its verb. Object#method takes a name,
  # and raises where nothing is handed to it.
  def test_a_call_that_hands_no_name_on_names_no_method
    %w[method public_method send].each do |name|
      asked = call(name, [], line: 6, reached: [], receiver: "call", receiver_type: "untyped", kind: "untyped")
      assert_equal({ "item" => "::Integer" }, decide(method, [call, asked]), name)
      refute_empty P.seen([method], [call, asked], [], {}), name
      handed = call(name, [["lvar", "untyped"], ["int", "::Integer"]], line: 6, reached: [], receiver: "call", receiver_type: "untyped", kind: "untyped")
      assert_empty P.seen([method], [call, handed], [], {}), name
      assert_empty P.seen([method], [call, asked.with(spread: "a splat")], [], {}), name
    end
  end

  # The checker reads no code in a string, so a string that holds the name,
  # and one the text does not give, may call it.
  def test_a_string_run_as_code_that_may_name_it_opens_it
    reason = { "item" => "the string run as code at app/models/crate.rb:1 may call it, so sigfactory leaves its parameters untyped" }
    ['c.instance_eval("x = stow(5)")', "Crate.class_eval(code)", 'eval("self.#{name}(5)")', "Crate.class_eval <<~CODE\n  def go = stow(5)\nCODE\n"].each do |text|
      assert_equal reason, decide(method, [call], P.names_in(PATH, text)), text
    end
    ['c.instance_eval("unstow(5)")', "c.instance_eval { size }", 'puts("x = stow(5)")'].each { |text| assert_equal({ "item" => "::Integer" }, decide(method, [call], P.names_in(PATH, text)), text) }
  end

  # Code in a string may take the name from a value too, on self or on any
  # other object, and it may not parse where it stands.
  def test_a_string_run_as_code_that_computes_a_name_opens_every_method
    reason = { "item" => "the string run as code at app/models/crate.rb:1 may call it, so sigfactory leaves its parameters untyped" }
    ["send(name, 5)", "other.send(name, 5)", "public_send(:send, name, 5)", "method(name).call(5)", "alias_method(:other, name)", "public(*names)", "eval(code)",
     "send(%(st\#{:ow}), 5)", "[5].each(&name)", "def map(&) = other.instance_exec(&)", "if size"].each do |code|
      assert_equal reason, decide(method, [call], P.names_in(PATH, "Crate.class_eval(#{code.dump})")), code
    end
    ["send(:size, 5)", "other.public_send(:size)", "[5].each(&:size)", "public :size"].each do |code|
      assert_equal({ "item" => "::Integer" }, decide(method, [call], P.names_in(PATH, "Crate.class_eval(#{code.dump})")), code)
    end
  end

  # The name of a writer is no word of the code that calls it.
  # A string is code by whichever way it reaches the call that runs it.
  def test_code_in_a_string_that_another_call_runs
    ran = ->(code) { P.names_in(PATH, code).select { _1.how == "run" }.map(&:name).then { |names| names.include?(nil) ? nil : names } }
    ['send(:class_eval, "stow(5)")', 'crate.public_send(:instance_eval, "self.stow = 5")', 'try(:instance_eval, "stow(5)")', 'ERB.new("<%= stow(5) %>").result(binding)'].each { |code| assert_includes ran.(code), "stow", code }
    assert_includes ran.('eval("class Box < Crate; def stow=(item); super(:odd); end; end")'), "stow="
    ['method(:instance_eval).call("stow(5)")', "alias_method :run, :instance_eval", "alias run instance_eval", '[self, "stow(5)"].reduce(:instance_eval)', "codes.each(&:eval)", "send(:eval, code)", "ERB.new(text)"].each { |code| assert_nil ran.(code), code }
    ["respond_to?(:instance_eval)", "private :eval", "name == :eval", 'ERB.new(File.read("a.erb"))'].each { |code| assert_empty ran.(code), code }
    # A call of `method` or `try` that is given no name takes none.
    assert_equal %w[request method], ran.('eval("request.method")')
  end

  def test_a_string_run_as_code_that_writes_opens_the_writer
    writer = method("item=")
    names = ->(code) { P.names_in(PATH, "Crate.class_eval(#{code.dump})").select { _1.how == "run" }.map(&:name) }
    ["self.item = 5", "self.item ||= 5", "self.item &&= 5", "self.item += 5", "self.item, size = 5, 1", "for self.item in [5] do end", "begin; go; rescue => self.item; end"].each do |code|
      assert_includes names.(code), "item=", code
      assert_equal "the string run as code at app/models/crate.rb:1 may call it", P.in_a_string(writer, P::Names.new(P.names_in(PATH, "Crate.class_eval(#{code.dump})"))), code
    end
    refute_includes names.("self.item"), "item="
    assert_includes names.("self[1] ||= 5"), "[]="
  end

  # A class that the string makes calls the initialize above it with super.
  def test_a_string_run_as_code_that_calls_super_opens_initialize
    built = method("initialize")
    found = P.names_in(PATH, "eval(#{"class Box < Crate\n  def initialize(item) = super(5)\nend".dump})")
    assert_equal "the string run as code at app/models/crate.rb:1 may call it", P.in_a_string(built, P::Names.new(found))
    assert_nil P.in_a_string(built, P::Names.new(P.names_in(PATH, "eval(\"class Box < Crate; end\")")))
  end

  # A file whose calls the checker did not answer spells a writer without
  # its sign.
  def test_an_unread_file_that_spells_a_writer_opens_it
    writer = method("item=")
    assert_equal "lib/x.rb names it, and the checker gave no answer for that file, so sigfactory leaves its parameters untyped", P.unread(writer, P.words("lib/x.rb" => "self.item = 5"))
    assert_nil P.unread(writer, P.words("lib/x.rb" => "self.size = 5"))
    end

  # A template that no file holds is a string run as code too. ERB may run
  # one apart from the object around it, but a tag can still enter the object
  # (`<% box.instance_eval { stow(5) } %>`).
  def test_a_template_in_a_string_that_may_name_it_opens_it
    reason = { "item" => "the string run as code at app/models/crate.rb:1 may call it, so sigfactory leaves its parameters untyped" }
    pages = ['render(inline: "<%= stow(5) %>")', 'page = { "inline" => "<%= stow(5) %>" }', "render(inline: page)", 'render inline: "<%= #{name} %>"']
    strings = ['ERB.new("<%= stow(5) %>").result', "::ERB.new(page)"]
    plain = ['render(inline: "<%= size %>")', "serve(inline: true)", 'ERB.new(File.read("stow.erb")).result', 'ERB.new("<%= size %>")', 'Page.new("stow(5)")']
    typed = { "item" => "::Integer" }
    (pages + strings).each { |text| assert_equal [reason, reason], [decide(method, [call], P.names_in(PATH, text)), public_decide(method, [call], P.names_in(PATH, text))], text }
    plain.each { |text| assert_equal [typed, typed], [decide(method, [call], P.names_in(PATH, text)), public_decide(method, [call], P.names_in(PATH, text))], text }
    assert_equal reason, public_decide(method, [call], P.names_in(PATH, 'c.instance_eval("x = stow(5)")'))
  end

  # The ways to run or publish a method by a name that no send takes.
  def test_a_name_that_comes_in_another_place_opens_it
    inside = ->(text) { decide(method, [call], P.names_in(PATH, "class Crate\n  #{text}\nend")) }
    typed = { "item" => "::Integer" }
    ["def a(name) = to_enum(name, 5).each { 1 }", "alias_method :twin, NAME", "rescue_from Lost, with: NAME", "validates :size, with: name", "OPTS = { with: [:st, :ow].join }", "OPTS[:with] = name", "has_many :rows, before_add: name", "accepts_nested_attributes_for :rows, \"reject_if\" => name", "def self.relay(name, with:) = send(name, with:)", "send(:public, *NAMES)", "def self.private(*) = nil",
     "def a = `bin/rails runner 'Crate.new.send(:stow, 5)'`", "def a = system(\"bin/rails runner 'Crate.new.send(:stow, 5)'\")", "def a = spawn(\"ruby -Ilib -e 'Crate.new.send(:stow, 5)'\")"].each { |text| refute_equal typed, inside.(text), text }
    ["def a = to_enum(:each, 5)", "alias_method :twin, :size", "rescue_from Lost, with: :lost", "validates :size, format: { with: PATTERN }", "validates_format_of :size, :with => PATTERN, :allow_nil => true", "normalizes :size, with: -> { it }", "validates :size, with: /a/", "def a = fill_in(\"size\", with: text)", "send(:public, :size)", "def a = \"Ruby and Rails stow it\"", "def a = \"stow it\""].each { |text| assert_equal typed, inside.(text), text }
  end

  # A call in a block that the checker reads on the class around, which has a
  # method of the name too, may run on the object that the block is given to.
  def test_a_call_in_a_block_that_may_run_on_another_object_reaches_a_public_method
    around = call("stow", [["\"a\"", "::String"]], line: 3, reached: ["::Shelf#stow"])
    decided = ->(body) { public_decide(method, [call, around], P.names_in(PATH, "class Shelf\n  def stow(x) = x\n  #{body}\nend")).fetch("item") }
    ["def go(c) = c.instance_eval { stow(\"a\") }", "def go = -> { stow(\"a\") }", "def go(c) = c.class_eval { def x = stow(\"a\") }"].each { |body| refute_equal "::Integer", decided.(body), body }
    ["def go(c) = stow(\"a\")", "def go(c) = [1].each { stow(\"a\") }"].each { |body| assert_equal "::Integer", decided.(body), body }
  end

  # A `private_class_method` of the app's own gets the name, and may call it.
  def test_a_def_that_takes_the_place_of_a_visibility_call_opens_a_public_method
    text = "class Crate\n  def self.private_class_method(name) = send(name, 5)\n  private_class_method :stow\nend"
    assert_equal "::Integer", public_decide(method, [call], P.names_in(PATH, "class Crate\n  private_class_method :stow\nend")).fetch("item")
    assert_match(/the def of private_class_method at app.models.crate.rb:2 may call/, public_decide(method, [call], P.names_in(PATH, text)).fetch("item"))
  end

  # Another class can hold the name that a macro takes.
  def test_a_handler_named_in_another_class_opens_it
    refute_equal({ "item" => "::Integer" }, decide(method, [call], P.names_in(PATH, "class Shelf\n  OPTS = { with: name }\nend")))
  end

  # An iterator of the checked code's own may run its block on any object.
  def test_a_block_of_an_iterator_the_code_defines_opens_it
    text = "class Other\n  def go(c) = c.map { stow(5) }\n  def map(&) = instance_exec(&)\nend"
    assert_equal({ "item" => "the block around the call of stow at app/models/crate.rb:2 may run on another object, so sigfactory leaves its parameters untyped" },
                 decide(method, [call], P.names_in(PATH, text)))
  end

  # It does only where a call around the block has its name, and where the def
  # may hand the block to something else than a yield or an iterator.
  def test_an_iterator_that_keeps_the_self_of_its_block_opens_nothing
    decided = ->(line, around = "map") { decide(method, [call], P.names_in(PATH, "class Other\n  def go(c) = c.#{around} { stow(5) }\n  #{line}\nend")).fetch("item") }
    ["def map = @rows.size", "def map\n yield 1\n end", "def map(&block) = @rows.map(&block)", "def map(&) = @rows.each(&)", "def map(&block)\n return to_enum(:map) unless block\n block.call(1)\n block.(2)\n super\n end",
     "def each(&) = instance_exec(&)", "alias_method :each, :go", "def map(&block) = block.nil? ? 1 : @rows.sum { |row| block[row] }"].each do |line|
      assert_equal "::Integer", decided.call(line), line
    end
    ["def map(&block) = instance_exec(&block)", "def map(&) = run(&)", "def map(...) = run(...)", "def map(&block) = run(block)", "def map(&block) = @block = block", "def map(&block)\n mine = block\n instance_exec(&mine)\n end",
     "def map(&block) = block.binding", "def map(&block) = @rows.each { instance_exec(1, &block) }", "def map(&block) = super { instance_exec(&block) }", "alias map run", "alias_method :map, :run", "define_method(:map) { |&b| instance_exec(&b) }"].each do |line|
      assert_match(/may run on another object/, decided.call(line), line)
    end
  end

  # Active Support runs the block of `test` on an object of the class around,
  # which the checker reads it on, and the helpers of a test yield.
  def test_a_block_of_a_test_opens_nothing
    decided = ->(body, more = "") { decide(method, [call], P.names_in(PATH, "class OtherTest < ActiveSupport::TestCase\n  #{body}\nend\n#{more}")).fetch("item") }
    ["test \"a\" do\n stow(5)\n end", "setup { stow(5) }", "teardown { stow(5) }", "%w[a b].each { |word| test(word) { stow(5) } }",
     "test \"a\" do\n assert_difference(-> { Order.count }) { travel_to(now) { stow(5) } }\n end"].each { |body| assert_equal "::Integer", decided.(body), body }
    ["other.test(\"a\") { stow(5) }", "def go = test(\"a\") { stow(5) }", "included { test(\"a\") { stow(5) } }", "test(\"a\") { run { stow(5) } }", "test(\"a\") { -> { stow(5) } }",
     "test(\"a\") { page.assert_difference(1) { stow(5) } }"].each { |body| assert_match(/may run on another object/, decided.(body), body) }
    assert_match(/may run on another object/, decided.("test(\"a\") { stow(5) }", "class Runner\n  def self.test(name, &) = Shelf.new.instance_exec(&)\nend"))
  end

  # Ruby runs the block of Data.define on the class it makes, and a concern's
  # class_methods on its module ClassMethods.
  def test_a_block_that_is_the_body_of_a_class_opens_nothing
    decided = ->(text, owner = "::Crate") { decide(method(owner:, callers: [owner]), [call(reached: ["#{owner}#stow"])], P.names_in(PATH, text)).fetch("item") }
    ["Line = Data.define(:sku) do\n def self.of(x) = stow(x)\nend", "module Shop\n Line = Struct.new(:sku) do\n def go = stow(5)\n end\nend"].each { |text| assert_equal "::Integer", decided.(text), text }
    concern = "module Kept\n extend ActiveSupport::Concern\n class_methods do\n def go = stow(5)\n end\nend"
    assert_equal "::Integer", decided.(concern, "::Kept::ClassMethods")
    ["Line = Data.define(:sku) { instance_eval { stow(5) } }", "Line = Data.define(*KEYS) { def go = stow(5) }", "Line = Widget.define(:sku) { def go = stow(5) }", "run { Line = Data.define(:sku) { def go = stow(5) } }",
     "module Kept\n class_methods do\n def go = stow(5)\n end\nend"].each { |text| assert_match(/may run on another object/, decided.(text), text) }
  end

  # A subclass may publish the method, and the receiver of an unresolved
  # call is unknown, so the name alone decides.
  def test_a_visibility_call_that_may_publish_the_name_opens_a_private_method
    names = ->(line) { P.names_in(PATH, "class Case < Crate\n  #{line}\nend") }
    method = method(callers: ["::Crate", "::Case"])
    reason = { "item" => "a visibility call at app/models/crate.rb:2 may make it public, so sigfactory leaves its parameters untyped" }
    ["public :stow", "public \"stow\"", "protected :stow", "public(*private_instance_methods)", "public list", "Case.public(name)"].each do |line|
      assert_equal reason, decide(method, [call], names.(line)), line
    end
    ["public :size", "private :stow", "public", "public def size = 1", "public attr_reader(:size)", "public memoize(def size = 1)"].each do |line|
      assert_equal({ "item" => "::Integer" }, decide(method, [call], names.(line)), line)
    end
  end

  # `public` in the body of a class that is none of the method's own reaches
  # another method. Elsewhere it may be any class.
  def test_a_visibility_call_in_another_class_publishes_nothing_of_this_one
    decided = ->(text, method = method()) { decide(method, [call], P.names_in(PATH, text)).fetch("item") }
    ["class Shelf\n  public(*NAMES)\nend", "module Shelf\n  public :stow\nend", "module Shop\n  class Crate\n    public(*NAMES)\n  end\nend"].each do |text|
      assert_equal "::Integer", decided.(text), text
    end
    ["class Crate\n  public(*NAMES)\nend", "class Shelf\n  NAMES.each { public _1 }\nend", "class Shelf\n  def self.open(*names) = public(*names)\nend", "class Shelf\n  class << self\n    public(*NAMES)\n  end\nend",
     "class Shelf\n  Crate.send(:public, *NAMES)\nend", "module Shop\n  class ::Crate\n    public(*NAMES)\n  end\nend", "module Shelf\n  extend ActiveSupport::Concern\n  included { public(*NAMES) }\nend"].each do |text|
      assert_match(/may make it public/, decided.(text), text)
    end
    assert_match(/may make it public/, decided.("class Shelf\n  public(*NAMES)\nend", method(owner: "::Object", callers: ["::Object"])))
    { "Shelf = Crate.clone" => /may make it public/, "Shelf = Shop::Crate.dup" => /may make it public/, "class Crate\n  def self.copy = clone\nend" => /may make it public/, "Shelf = self.dup" => /may make it public/, "Shelf = API.dup" => /may make it public/,
      "ITEMS.dup" => /\A::Integer\z/, "Crate::EMPTY_ROW.dup" => /\A::Integer\z/, "class Crate\n  def copy = dup\nend" => /\A::Integer\z/ }.each do |text, expected|
      assert_match expected, decided.("#{text}\nclass Shelf\n  public(*NAMES)\nend"), text
    end
  end

  def test_a_call_with_no_argument_in_a_block_opens_only_a_method_that_takes_none
    names = P.names_in(PATH, "class Shelf\n  included { before { stow } }\nend")
    assert_equal({ "item" => "::Integer" }, decide(method, [call], names))
    assert_equal("a call at app/models/crate.rb:2 may run it with no argument, which leaves it to its default, so sigfactory leaves it untyped", decide(method("stow", [parameter("opt", "item")]), [call], names).fetch("item"))
    assert_match(/may run on another object/, decide(method, [call], P.names_in(PATH, "class Shelf\n  included { before { stow(*all) } }\nend")).fetch("item"))
  end

  def test_a_call_in_a_block_of_another_class_opens_it
    names = ->(owner, body) { P.names_in(PATH, "class #{owner}\n  def go(c) = #{body}\nend") }
    reason = { "item" => "the block around the call of stow at app/models/crate.rb:2 may run on another object, so sigfactory leaves its parameters untyped" }
    ["c.instance_eval { stow(5) }", "c.instance_exec(5) { |n| self.stow(n) }", "-> { stow(5) }", "c.instance_eval { def x = stow(5) }", "c.instance_eval { map { stow(_1) } }", "super { stow(5) }"].each do |body|
      assert_equal reason, decide(method, [call], names.("Other", body)), body
      assert_equal({ "item" => "::Integer" }, decide(method, [call], names.("Crate", body)), body)
    end
    ["stow(5)", "c.each { _1.stow(5) }", "c.map { stow(5) }", "c.each { |x| x.map { stow(_1) } }"].each { |body| assert_equal({ "item" => "::Integer" }, decide(method, [call], names.("Other", body)), body) }
  end

# singleton_method hands out a Method of a singleton method, private or
# not, as ClosedWorld lists among the method objects.
def test_singleton_method_by_a_name_that_is_no_literal_opens_it
  sent = call("singleton_method", [["lvar", "::Symbol"]], line: 6, reached: ["::Object#singleton_method"], receiver: "lvar", receiver_type: "::Crate | nil")
  reason = "a call of singleton_method at app/models/crate.rb:6 on a receiver that may be any object names its method at run time, so sigfactory leaves its parameters untyped"
  assert_equal({ "item" => reason }, decide(method, [call, sent]))
end

  # Ruby's public_send and public_method refuse a private method, and
  # Active Support's try calls public_send, so none of them opens a
  # private method. They still open a public one, and an initialize, which
  # `kind.public_send(way, 1)` runs where way is "new".
  def test_a_send_that_reaches_public_methods_alone_opens_no_private_one
    %w[public_send public_method try try!].each do |name|
      sent = call(name, [["lvar", "::Symbol"], ["int", "::Integer"]], line: 6, reached: ["::Kernel##{name}"], receiver: "lvar", receiver_type: "untyped")
      assert_equal({ "item" => "::Integer" }, decide(method, [call, sent]), name)
      built = call("new", reached: ["::Crate.new"], receiver: "const")
      %w[untyped ::Class singleton(::Crate)].each do |type|
        assert_match(/names its method at run time/, decide(method("initialize"), [built, sent.with(receiver_type: type, kind: "typed")])["item"], "#{name} #{type}")
      end
      %w[::Crate singleton(::Order) ::Order].each { |type| assert_equal({ "item" => "::Integer" }, decide(method("initialize"), [built, sent.with(receiver_type: type, kind: "typed")]), "#{name} #{type}") }
      assert_empty P.seen([method], [call, sent], [], {}), "#{name} may reach a public method"
      dynamic = P::Name.new(path: PATH, line: 8, owner: "::Crate", name: nil, how: "public", passes: nil, around: [])
      assert_equal({ "item" => "::Integer" }, decide(method, [call], [dynamic]), name)
      assert_empty P.seen([method], [call], [dynamic], {}), "#{name} on self may reach a public method"
    end
  end

  def test_a_call_of_the_name_the_checker_could_not_resolve_opens_it
    reason = "the checker could not resolve the call at app/models/crate.rb:5 (untyped), which may reach it, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => reason }, decide(method, [call, call(line: 5, kind: "untyped", reached: [])]))
    assert_equal({ "item" => reason }, decide(method, [call, call(line: 5, kind: "untyped", reached: [], receiver: "self")]))
    assert_equal({ "item" => "::Integer" }, decide(method, [call, call(line: 5, kind: "untyped", reached: [], receiver: "lvar")]),
                 "a private method is called through self alone")
  end

  def test_new_on_an_untyped_receiver_opens_every_initialize
    found = method("initialize")
    calls = [call("new", reached: ["::Crate.new"], receiver: "const"), call("new", line: 5, kind: "untyped", reached: [], receiver: "lvar")]
    assert_equal({ "item" => "the checker could not resolve the call at app/models/crate.rb:5 (untyped), which may reach it, so sigfactory leaves its parameters untyped" },
                 decide(found, calls))
  end

  def test_a_text_that_spells_new_opens_initialize
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    { "Crate.method(:new)" => ":new", "kind.public_send(\"new\", 1)" => "\"new\"", "alias make new" => ":new" }.each do |text, spelled|
      names = P.names_in("lib/make.rb", "#{text}\n")
      assert_equal({ "item" => "#{spelled} at lib/make.rb:1 names it, and something may call it by that name, so sigfactory leaves its parameters untyped" },
                   P.decide([method("initialize")], calls, names).to_h { [_1.parameter, _1.type || _1.reason] })
    end
  end

  def test_a_call_of_initialize_opens_it
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    again = names("class Crate\n  def reset = initialize(0)\nend\n")
    assert_equal({ "item" => "the call at app/models/crate.rb:2 runs an initialize again, so sigfactory leaves its parameters untyped" },
                 decide(method("initialize"), calls, again))
    assert_equal({ "item" => "::Integer" }, decide(method("initialize"), calls, names("class Crate\n  def initialize(item) = super()\nend\n")), "a super is no such call")
  end

  def test_a_name_of_an_action_opens_no_initialize
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    quiet = ["before_action :load, only: %i[new create]", "resources :crates, except: :new", "render :new, status: 422", "render action: \"new\"",
             "test(\"new\") { nil }", "state == \"new\"", "\"new\" != state", "{ \"new\" => 1 }", "state = \"new\""]
    quiet.each { |text| assert_equal({ "item" => "::Integer" }, decide(method("initialize"), calls, names(text)), text) }
    ["alias render public_send", "alias_method :render, :public_send"].each do |text|
      assert_match(/\Arender at .* may be another method under that name/, decide(method("initialize"), calls, names("#{text}\nrender :new, 1"))["item"], text)
      assert_equal({ "item" => "::Integer" }, decide(method("initialize"), calls, names("#{text}\nrender :edit, 1")), text)
    end
    assert_match(/names the method it calls at run time/, decide(method("initialize"), calls, names("def_delegator :crate, :public_send, :render"))["item"])
    ["Crate.method(:new)", "delegate :new, to: :crate", "values.map(&:new)", "pick([:new])", "render pick(:new)", "crate.render(:new)"].each do |text|
      assert_match(/names it, and something may call it by that name/, decide(method("initialize"), calls, names(text))["item"], text)
    end
    # The checker reports no call by these, so any of them may take the name
    # that a table gives an action.
    ["Crate.enum_for(OPTIONS[:only], 1)", "Crate.to_enum(name)", "def_delegator :crate, OPTIONS[:only], :make", "delegate(*NAMES, to: :crate)"].each do |text|
      assert_match(/names it, and something may call it by that name/, decide(method("initialize"), calls, names("OPTIONS = { only: :new }\n#{text}"))["item"], text)
    end
    ["Crate.enum_for(:each)", "def each = to_enum(__method__)", "delegate :size, to: :crate"].each do |text|
      assert_equal({ "item" => "::Integer" }, decide(method("initialize"), calls, names("OPTIONS = { only: :new }\n#{text}")), text)
    end
  end

  def test_an_unresolved_new_on_a_constant_of_another_class_leaves_initialize_closed
    found = method("initialize", callers: ["::Crate", "::Tin"])
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    refused = call("new", [["lvar", "untyped"]], line: 5, kind: "error", reached: [], receiver: "const", receiver_type: "singleton(::IPAddr)")
    assert_equal({ "item" => "::Integer" }, decide(found, calls + [refused]))
    opened = "the checker could not resolve the call at app/models/crate.rb:5 (error), which may reach it, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => opened }, decide(found, calls + [refused.with(receiver_type: "singleton(::Tin)")]), "a caller class itself")
    assert_equal({ "item" => opened }, decide(found, calls + [refused.with(receiver: "lvar")]), "a local may hold any class")
    assert_equal({ "item" => opened }, decide(found, calls + [refused.with(receiver_type: "(singleton(::IPAddr) | singleton(::Tin))")]), "a union may be a caller")
    assert_equal({ "item" => opened.sub("(error)", "(untyped)") }, decide(found, calls + [refused.with(kind: "untyped", receiver_type: "untyped")]))
  end

  # A new on self builds the class of self or one below it.
  def test_an_unresolved_new_on_the_self_of_another_class_leaves_initialize_closed
    found = method("initialize", callers: ["::Crate"]).with(above: ["::Shelf"])
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    built = call("new", [], line: 5, kind: "error", reached: [], receiver_type: "singleton(::Tin)", spread: "a keyword splat")
    [built, built.with(receiver: "self")].each { assert_equal({ "item" => "::Integer" }, decide(found, [*calls, _1])) }
    [built.with(receiver_type: nil), built.with(receiver_type: "singleton(::Crate)"), built.with(receiver_type: "singleton(::Shelf)"), built.with(receiver: "lvar", receiver_type: nil)].each do |open|
      assert_match(/crate.rb:5/, decide(found, [*calls, open]).fetch("item"))
    end
  end

  def test_a_class_made_from_it_or_an_instance_allocated_opens_its_initialize
    found = method("initialize", callers: ["::Crate", "::Tin"])
    made = call("new", [["const", "singleton(::Tin)"]], line: 6, reached: ["::Class.new"], receiver: "const", receiver_type: "singleton(::Class)")
    calls = [call("new", reached: ["::Crate.new"], receiver: "const")]
    reason = "new at app/models/crate.rb:6 may build an instance without a call of new sigfactory sees, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => reason }, decide(found, calls + [made]))
    assert_equal({ "item" => "::Integer" }, decide(found, calls + [made.with(arguments: [["const", "singleton(::Shelf)"]])]))
    assert_equal({ "item" => "::Integer" }, decide(found, calls + [made.with(arguments: [])]), "Class.new with no superclass makes no Crate")
    allocated = call("allocate", [], line: 6, reached: ["::Class#allocate"], receiver: "const", receiver_type: "singleton(::Crate)")
    assert_equal({ "item" => reason.sub("new at", "allocate at") }, decide(found, calls + [allocated]))
  end

  def test_names_in_finds_symbols_strings_and_sends_by_a_name_that_is_no_literal
    text = <<~RUBY
      module Store
        class Crate
          before_save :stow
          private :hidden
          LABEL = "wrap"

          def go(name) = send(name)
          def literal = send(:fixed)
          def other(box) = box.send(name)
          def asked(name) = try(name)
          def keyed = run(size: 1, mode: :fast)
        end
      end
    RUBY
    found = P.names_in(PATH, text).map { [_1.line, _1.owner, _1.name, _1.how] }
    assert_equal [
      [3, "::Store::Crate", "stow", "symbol"],
      [5, "::Store::Crate", "wrap", "string"],
      [7, "::Store::Crate", nil, "dynamic"],
      [8, "::Store::Crate", "fixed", "symbol"],
      [10, "::Store::Crate", nil, "public"],
      [11, "::Store::Crate", "fast", "symbol"]
    ], found
  end

  def test_a_public_method_is_seen_when_only_calls_on_self_the_checker_resolved_reach_it
    found = method("stow")
    seen = Set[["::Crate", :stow]]
    assert_equal seen, P.seen([found], [call, call(line: 4, receiver: "self")], [], {})
    other = call("stow", line: 8, receiver: "lvar", receiver_type: "::Crate")
    assert_empty P.seen([found], [call, other], [], {}), "a caller on another receiver did what the walk does not see"
    unresolved = call("stow", line: 9, kind: "untyped", receiver: "lvar", reached: [])
    assert_empty P.seen([found], [call, unresolved], [], {}), "an untyped receiver may be a crate"
    elsewhere = call("stow", line: 9, receiver: "lvar", receiver_type: "::Box", reached: ["::Box#stow"])
    assert_equal seen, P.seen([found], [call, elsewhere], [], {}), "a call that reaches another method is not one of its"
    assert_empty P.seen([found], [call], [], { "stow" => "app/views/crates/show.html.erb" })
    assert_empty P.seen([found], [call], [P::Name.new(path: PATH, line: 2, owner: "::Crate", name: "stow", how: "symbol", passes: nil, around: [])], {})
    assert_empty P.seen([method("stow", open: "Rails runs it")], [call], [], {})
    assert_empty P.seen([found], [], [], {}), "no call reaches it"
  end

  # A file the checker gave no answer for may hold a call of the method,
  # which no call the checker answered with shows.
  def test_a_file_the_checker_gave_no_answer_for_keeps_a_method_it_names_open
    words = P.words({ "app/helpers/crate_helper.rb" => "def wrap = stow(item)\n", "app/models/crate.rb" => "stow(1)\n" })
    assert_equal "app/helpers/crate_helper.rb", words["stow"]
    found = P.decide([method], [call], [], unchecked: words).to_h { [_1.parameter, _1.reason] }
    assert_equal({ "item" => "app/helpers/crate_helper.rb names it, and the checker gave no answer for that file, so sigfactory leaves its parameters untyped" }, found)
    assert_equal({ "item" => "::Integer" }, decide(method, [call]), "with every file answered the call decides it")
    # A reason the checked code gives comes first, as it holds whichever
    # checker gave no answer for the other file.
    sent = call("send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 6, reached: ["::BasicObject#__send__"], receiver: "lvar", receiver_type: "::Crate | nil")
    reason = "a call of send at app/models/crate.rb:6 on a receiver that may be any object names its method at run time, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => reason }, P.decide([method], [call, sent], [], unchecked: words).to_h { [_1.parameter, _1.reason] })
  end

  # Where no text hands an object of the class to a library, the calls that
  # the texts show on it are all that run the method: a name that is spelled
  # elsewhere and a call on an unknown value say nothing.
  def test_a_method_of_a_kept_object_takes_what_its_own_calls_pass
    left = "so sigfactory leaves its parameters untyped"
    held = ->(*calls, named: [], maybe: []) { { ["::Crate", false] => Sigfactory::UnsharedObjects::Kept.new(calls: calls.to_set, named: named.to_set, maybe: maybe.to_set, needs: Set.new, objects: true, thrown: false) } }
    decide = lambda do |calls, kept, names = [], **options|
      P.decide_public([method(callers: nil, **options)], calls, names, { "stow" => "bin/run" }, kept: kept).to_h { [_1.parameter, _1.type || _1.reason] }
    end
    spelled = P.names_in(PATH, "Registry.on(:stow)\nx.send(name, 1)")
    unknown = call("stow", [["str", "::String"]], line: 9, kind: "untyped", reached: [], receiver: "lvar")

    assert_equal({ "item" => "::Integer" }, decide.([call], held.([PATH, 3, "stow"]), spelled))
    refute_equal({ "item" => "::Integer" }, decide.([call], {}, spelled))
    # A call on an unknown value may run on one of the kept objects, also where
    # the texts follow none to it: the way there may be one that nobody listed.
    may = "the call at #{PATH}:9 passes ::String and may reach it, on a receiver the checker does not know, so sigfactory leaves it untyped"
    assert_equal({ "item" => may }, decide.([call, unknown], held.([PATH, 3, "stow"]), spelled))
    assert_equal({ "item" => "the check does not read the call at bin/run:4, #{left}" }, decide.([call], held.([PATH, 3, "stow"], maybe: [["bin/run", 4, "stow"]])))
    assert_equal({ "item" => "a text calls stow on it by its name, #{left}" }, decide.([call], held.([PATH, 3, "stow"], named: %w[stow])))
    assert_equal({ "item" => "the check does not read the call at bin/run:2, #{left}" }, decide.([call], held.([PATH, 3, "stow"], ["bin/run", 2, "stow"])))
    assert_equal({ "item" => "no call the checker read reaches it, #{left}" }, decide.([], held.()))
    assert_equal({ "item" => "Kernel is open, #{left}" }, decide.([call], held.([PATH, 3, "stow"]), open: "Kernel is open"))
    # A copy of the class has a private method too, which it may make public.
    opened = P.names_in(PATH, "Shelf = Crate.clone\nclass Shelf\n  public(*NAMES)\nend")
    own = ->(names) { P.decide([method], [call], names, kept: held.([PATH, 3, "stow"])).to_h { [_1.parameter, _1.type || _1.reason] } }
    assert_equal({ "item" => "::Integer" }, own.([]))
    assert_equal({ "item" => "a visibility call at #{PATH}:3 may make it public, #{left}" }, own.(opened))
    # A call on self in a block runs on it where the texts say that it may.
    alone = call("stow", [["str", "::String"]], line: 9, kind: "untyped", reached: [], receiver: nil)
    assert_equal({ "item" => "::Integer" }, decide.([call, alone], held.([PATH, 3, "stow"])))
    assert_equal({ "item" => may }, decide.([call, alone], held.([PATH, 3, "stow"], maybe: [[PATH, 9, "stow"]])))
  end

  # Those calls run a public method of any object as well.
  def test_an_enumerator_of_a_computed_name_opens_a_public_method
    typed = ->(line) { public_decide(method, [call], P.names_in(PATH, "class Other\n  def go(held, name, memo) = #{line}\nend\n")).fetch("item") }
    ["held.to_enum(name).each(memo) {}", "held.enum_for(name, memo)", "assert_operator(held, name, memo)", "def_delegator(:@held, name, :other)"].each do |line|
      assert_equal "a call at #{PATH}:2 names the method it calls at run time, so sigfactory leaves its parameters untyped", typed.(line), line
    end
    ["held.to_enum(:each, memo)", "assert_operator(held, :<, memo)"].each { assert_equal "::Integer", typed.(_1), _1 }
  end

  def public_decide(method, calls, names = [], unread = {}) = P.decide_public([method], calls, names, unread).to_h { [_1.parameter, _1.type || _1.reason] }

  def test_a_leading_expansion_can_supply_both_selectors
    ["public_send(*xs)", "public_send(...)", "self&.public_send(*)",
     "other.__send__(*xs)", "send(*xs)", "try(*xs)", "try!(...)"].each do |expr|
      params = expr.include?("...") ? "..." : (expr.end_with?("(*)") ? "*" : "*xs")
      text = "class Other; def go(#{params}) = #{expr}; end"
      assert Prism.parse(text).success?, expr
      names = P.names_in(PATH, text)
      decision = P.decide([method], [call], names).first
      assert_nil decision.type, expr
      assert_match(/forward another method name/, decision.reason, expr)
      assert_match(/forward another method name/, public_decide(method, [call], names).fetch("item"), expr)
    end
    names = P.names_in(PATH, "class Other; def go(*xs) = public_send(:size, *xs); end")
    assert_equal({ "item" => "::Integer" }, decide(method, [call], names))
  end

  def test_a_literal_dispatch_can_pass_another_selector
    ['public_send(:send, n, 1)', 'other.send("__send__", n, 1)', 'try(:method, n).call(1)',
     'public_send(:public_send, :send, n, 1)'].each do |expr|
      names = P.names_in(PATH, "class Other; def go(other, n) = #{expr}; end")
      decision = P.decide([method], [call], names).first
      assert_nil decision.type, expr
      assert_match(/forward another method name/, decision.reason, expr)
      assert_match(/forward another method name/, public_decide(method, [call], names).fetch("item"), expr)
    end
    named = P.names_in(PATH, 'class Crate; def go = public_send(:send, :stow, 1); end')
    assert_match(/:stow at/, decide(method, [call], named).fetch("item"))
    other = P.names_in(PATH, 'class Crate; def go = public_send(:send, :size); end')
    assert_equal({ "item" => "::Integer" }, decide(method, [call], other))
    names = P.names_in(PATH, 'class Crate; def go = public_send(:size); end')
    assert_equal({ "item" => "::Integer" }, decide(method, [call], names))
  end

  def test_names_in_counts_the_plain_arguments_a_send_passes
    text = "class Crate\n  def a(n) = send(n)\n  def b(n) = send(n, 1, 2)\n  def c(n, *r) = send(n, *r)\n  def d(n) = send(n, k: 1)\nend\n"
    assert_equal [0, 2, nil, nil], P.names_in(PATH, text).select { _1.how == "dynamic" }.map(&:passes)
  end

  def test_a_public_method_takes_every_call_of_its_name_on_any_receiver_in_the_closed_world
    found = method("stow")
    on_other = call("stow", [["str", "::String"]], line: 4, receiver: "lvar", receiver_type: "::Crate")
    assert_equal({ "item" => "::Integer | ::String" }, public_decide(found, [call, on_other]))
    # One on a value of no known class may reach it too, where Ruby would
    # take its arguments. It may as well reach a method of another class, so
    # it has to pass what the others do.
    loose = call("stow", [["int", "::Integer"]], line: 5, kind: "untyped", reached: [], receiver: "lvar")
    symbol = loose.with(arguments: [["sym", "::Symbol"]], line: 9)
    assert_equal "::Integer", public_decide(found, [call, loose]).fetch("item")
    assert_equal "::Integer | ::String", public_decide(found, [call, on_other, loose]).fetch("item")
    assert_equal "the call at app/models/crate.rb:9 passes ::Symbol and may reach it, on a receiver the checker does not know, so sigfactory leaves it untyped",
                 public_decide(found, [call, symbol]).fetch("item")
    assert_equal "::Symbol", public_decide(found, [symbol]).fetch("item")
    assert_match(/crate.rb:9 passes ::Symbol/, public_decide(found, [symbol, loose]).fetch("item"))
    assert_equal "::Integer | nil", public_decide(found, [call.with(arguments: [["nil", "nil"]]), loose]).fetch("item")
    assert_equal "::Integer", public_decide(found, [call, symbol.with(arguments: [])]).fetch("item")
    # A hash of keywords is one more argument of a method that names none.
    assert_match(/crate.rb:5 passes ::Hash\[untyped, untyped\]/, public_decide(found, [call, loose.with(arguments: [], keywords: { "size" => "::Integer" })]).fetch("item"))
    assert_match(/the value passed at app\/models\/crate.rb:5 is/, public_decide(found, [call, loose.with(arguments: [["lvar", "untyped"]])]).fetch("item"))
    # A receiver whose type is an interface answers with the method of any class.
    duck = call("stow", [["int", "::Integer"]], line: 6, reached: ["::Sigfactory::_Needs_stow#stow"], receiver: "lvar", receiver_type: "::Sigfactory::_Needs_stow")
    assert_equal "::Integer", public_decide(found, [call, duck]).fetch("item")
    assert_equal "::Integer", public_decide(found, [duck]).fetch("item")
    # One the checker resolved to another class's method is no call of it.
    elsewhere = call("stow", [["str", "::String"]], line: 7, reached: ["::Shelf#stow"], receiver: "lvar", receiver_type: "::Shelf")
    assert_equal "::Integer", public_decide(found, [call, elsewhere]).fetch("item")
    assert_equal "app/views/crates/show.html.erb names it, and the check does not read that file, so sigfactory leaves its parameters untyped",
                 public_decide(found, [call], [], { "stow" => "app/views/crates/show.html.erb" }).fetch("item")
    assert_equal "a view mixes in Crate, so sigfactory leaves its parameters untyped", public_decide(method(open: "a view mixes in Crate"), [call]).fetch("item")
  end

  # A new on a value of no known class may run any initialize that takes its
  # arguments, and a call on self that the checker did not resolve a private
  # method. Where the caller gives the literal defaults, each is weighed by
  # what it passes instead of leaving every parameter open.
  def test_an_unresolved_call_has_to_pass_what_the_others_do
    built = P::Method.new(owner: "::Crate", name: "initialize", parameters: [parameter("req", "item")], callers: ["::Crate"], open: nil, forwarders: [], above: [])
    made = call("new", reached: ["::Crate.new"], receiver: "const", receiver_type: "singleton(::Crate)")
    weigh = ->(method, calls, defaults = {}) { P.decide([method], calls, [], defaults:).first.then { _1.type || _1.reason } }
    other = call("new", [], line: 8, kind: "untyped", reached: [], receiver: "ivar", keywords: { "repo" => "::Repo", "at" => "::Time" })
    assert_match(/could not resolve the call at app\/models\/crate.rb:8/, P.decide([built], [made, other], []).first.reason)
    assert_match(/crate.rb:8 passes ::Hash\[untyped, untyped\] and may reach it/, weigh.(built, [made, other]), "its keywords arrive as one hash")
    assert_equal "::Integer", weigh.(built.with(parameters: [parameter("req", "item"), parameter("key", "size")]), [made, other])
    assert_equal "::Integer", weigh.(built, [made, other.with(keywords: {}, arguments: [["int", "::Integer"]])])
    assert_match(/crate.rb:8 passes ::String and may reach it/, weigh.(built, [made, other.with(keywords: {}, arguments: [["str", "::String"]])]))

    own = call("stow", line: 8, kind: "error", reached: [], receiver: nil)
    assert_equal "::Integer", weigh.(method, [call, own])
    assert_equal "::Integer", weigh.(method, [call, own.with(receiver: "lvar", arguments: [["str", "::String"]])]), "a private method takes no other receiver"

    # The checker holds a default to the type of its parameter.
    optional = method("stow", [parameter("opt", "item")])
    assert_match(/leaves it to its default/, weigh.(optional, [call.with(arguments: [])]))
    assert_equal "::Integer | nil", weigh.(optional, [call], { ["::Crate", "stow", "item"] => "nil" })
    assert_equal "::Integer | ::String", weigh.(optional, [call, call.with(arguments: [])], { ["::Crate", "stow", "item"] => "::String" })
  end

  def test_the_types_of_literal_defaults
    source = <<~RUBY
      class Crate
        def stow(a = nil, b = "x", c: :y, d: 1.5, e: a, f: "\#{b}", g: -1, &block) = a
        def self.pack(a = true) = a
      end
      class Crate
        def self.pack(a = 1) = a
        def lift(a = []) = a
        def turn(a = 1) = a
      end
      class Crate
        def turn = 1
      end
    RUBY
    methods = Sigfactory::Needs.new({ PATH => source }, ->(_, _) { [] }).methods
    assert_equal({ ["::Crate", "stow", "a"] => "nil", ["::Crate", "stow", "b"] => "::String", ["::Crate", "stow", "c"] => "::Symbol", ["::Crate", "stow", "d"] => "::Float",
                   ["::Crate", "stow", "f"] => "::String", ["::Crate", "stow", "g"] => "::Integer", ["::Crate", "self.pack", "a"] => "::Integer | bool" }, P.defaults(methods))
  end

  def test_a_send_by_a_computed_name_opens_only_the_methods_its_arguments_fit
    sent = call("public_send", [["lvar", "::String"]], line: 6, reached: ["::Kernel#public_send"], receiver: "lvar", receiver_type: "untyped")
    assert_equal({ "item" => "::Integer" }, public_decide(method, [call, sent]), "a call with no argument cannot run a method that requires one")
    optional = method("stow", [parameter("opt", "item")])
    assert_match(/a call at app\/models\/crate.rb:6 may run it with no argument/, public_decide(optional, [call, sent]).fetch("item"))
    dynamic = P::Name.new(path: PATH, line: 8, owner: "::Crate", name: nil, how: "dynamic", passes: 1, around: [])
    assert_match(/a call at app\/models\/crate.rb:8/, public_decide(method, [call], [dynamic]).fetch("item"))
    assert_equal "::Integer", public_decide(method, [call], [dynamic.with(passes: 0)]).fetch("item")
  end

  class Courier
    def take(first, *rest) = [first, *rest]
    def relay(*xs) = send(*xs)
    def forward(...) = send(...)
    def through(name, *args) = method(name).call(*args)
  end

  def test_an_expanded_selector_can_supply_any_positive_number_of_values
    Hegel.test(test_cases: 20, seed: 32) do |tc|
      count = tc.draw(integers(min_value: 1, max_value: 20))
      values = (1..count).to_a
      box = Courier.new
      assert_equal values, box.relay(:take, *values)
      assert_equal values, box.forward(:take, *values)
      assert_equal values, box.through(:take, *values)
    end
  end

  def test_selector_expansion_and_method_objects_do_not_bound_the_arity
    ["send(*xs)", "send(...)", "send(**xs)", "public_send(*xs)", "method(n).call(1)",
     "public_method(n).call(1)", "instance_method(n)", "alias_method(n, m)"].each do |expr|
      names = P.names_in(PATH, "class Crate; def go(n, ...); #{expr}; end; end")
      # Check the underlying arity evidence separately from the stronger relay veto.
      names = names.reject { _1.how == "relay" }
      assert_nil names.fetch(0).passes, expr
      assert_match(/names the method/, public_decide(method, [call], names).fetch("item"), expr)
    end
    %w[method public_method instance_method].each do |name|
      reader = call(name, [["lvar", "::Symbol"]], receiver: "lvar", receiver_type: "::Crate")
      assert_match(/names its method/, public_decide(method, [call, reader]).fetch("item"))
    end
    %w[send public_send __send__].each do |name|
      names = P.names_in(PATH, "class Crate; def go(n); #{name}(n); end; end")
      assert_equal 0, names.fetch(0).passes
      assert_equal "::Integer", public_decide(method, [call], names).fetch("item")
    end
  end

  def test_the_class_can_return_an_unbound_instance_method
    %w[instance_method public_instance_method].each do |name|
      reader = call(name, [["lvar", "::Symbol"]], receiver: "const", receiver_type: "singleton(::Crate)")
      %w[singleton(::Crate) ::Module ::Class].each do |type|
        assert_match(/names its method/, public_decide(method, [call, reader.with(receiver_type: type)]).fetch("item"))
      end
      assert_equal "::Integer", public_decide(method, [call, reader.with(receiver_type: "singleton(::Shelf)")]).fetch("item")
    end
    box = Courier.new
    assert_equal ["extra"], Courier.instance_method(:take).bind_call(box, "extra")
  end

  def test_a_class_method_takes_the_calls_on_its_class_and_on_the_relations_that_forward_to_it
    found = P::Method.new(owner: "::Crate", name: "self.stow", parameters: [parameter("req", "item")],
                          callers: ["::Crate", "singleton(::Crate)", "::Crate::ActiveRecord_Relation"], open: nil,
                          forwarders: ["::Crate::ActiveRecord_Relation#stow"])
    on_class = call("stow", reached: ["::Crate.stow"], receiver: "const", receiver_type: "singleton(::Crate)")
    on_relation = call("stow", [["str", "::String"]], line: 4, reached: ["::Crate::ActiveRecord_Relation#stow"],
                       receiver: "lvar", receiver_type: "::Crate::ActiveRecord_Relation")
    decided = P.decide_public([found], [on_class, on_relation], [], {})
    assert_equal [["self.stow", "item", "::Integer | ::String"]], decided.map { [_1.method, _1.parameter, _1.type] }
    # An instance method of the name is another method: its call does not count.
    on_instance = call("stow", [["sym", "::Symbol"]], line: 5, reached: ["::Crate#stow"], receiver: "lvar", receiver_type: "::Crate")
    assert_equal "::Integer | ::String", public_decide(found, [on_class, on_relation, on_instance]).fetch("item")
    sent = call("public_send", [["lvar", "::Symbol"], ["int", "::Integer"]], line: 6, reached: ["::Kernel#public_send"],
                receiver: "lvar", receiver_type: "::Crate::ActiveRecord_Relation")
    assert_match(/public_send at app\/models\/crate.rb:6/, public_decide(found, [on_class, sent]).fetch("item"))
    held = call("stow", [["ivar", "::Integer | nil"]], line: 8, reached: ["::Crate.stow"], receiver: "const", receiver_type: "singleton(::Crate)")
    assert_match(/instance variable that may be nil there/, public_decide(found, [on_class, held]).fetch("item"))
    assert_match(/:stow at/, public_decide(found, [on_class], [P::Name.new(path: PATH, line: 7, owner: nil, name: "stow", how: "symbol", passes: nil, around: [])]).fetch("item"))
  end

  # SPELLED_CALLERS: a call by a computed name is taken not to reach a
  # private method that no text spells.
  def test_under_the_premise_only_a_spelled_name_opens_a_private_method
    texts = ->(line) { { PATH => "class Crate\n  def fill(name) = #{line}\n  private def stow(item) = item\nend\n" } }
    decided = lambda do |line|
      names = texts.(line).flat_map { |path, text| P.names_in(path, text) }
      P.decide([method], [call], names, fitted: P.fitted(texts.(line))).first.then { _1.type || _1.reason }
    end
    ["send(name, 1)", "class_eval(\"def \#{name} = 1\")", "class_eval(name)", "send(\"\#{name}\", 1)", "puts(\"a \#{name} stow\")"].each { assert_equal "::Integer", decided.(_1), _1 }
    ["send(:stow, 1)", "send(\"st\#{name}\", 1)", "send(:\"\#{name}ow\", 1)", "class_eval(\"def \#{name} = stow(1)\")", "class_eval(\"st\#{name}(1)\")"].each do |line|
      assert_match(/leaves its parameters untyped/, decided.(line), line)
    end
    names = texts.("send(name, 1)").flat_map { |path, text| P.names_in(path, text) }
    assert_match(/names the method it calls at run time/, P.decide([method], [call], names).first.reason, "without the premise the send opens it")
    built = P.decide([method("initialize")], [call("new", reached: ["::Crate.new"], receiver: "const")], names, fitted: [])
    assert_match(/names the method it calls at run time/, built.first.reason, "a new reaches initialize by another name")
  end

  # A send that hands on nothing raises on a method that requires an
  # argument before its body runs. One that hands on something may run
  # `send` or `method`, which take more from elsewhere.
  def test_a_send_with_no_argument_opens_only_a_method_that_requires_none
    sent = call("send", [["lvar", "::Symbol"]], line: 6, reached: ["::BasicObject#__send__"], receiver: "lvar", receiver_type: "untyped")
    reason = "a call of send at app/models/crate.rb:6 on a receiver that may be any object names its method at run time, so sigfactory leaves its parameters untyped"
    assert_equal({ "item" => "::Integer" }, decide(method, [call, sent]), "no argument cannot fill a required one")
    assert_equal({ "item" => reason }, decide(method, [call, sent.with(arguments: [["lvar", "::Symbol"], ["int", "::Integer"]])]))
    assert_equal({ "item" => reason }, decide(method, [call, sent.with(arguments: [["lvar", "::Symbol"], ["lvar", "::Symbol"], ["int", "::Integer"]])]), "send(:send, :stow, 1)")
    optional = method("stow", [parameter("opt", "item")])
    assert_equal({ "item" => "a call at app/models/crate.rb:6 may run it with no argument, which leaves it to its default, so sigfactory leaves it untyped" }, decide(optional, [call, sent]))
    assert_equal({ "item" => reason }, decide(optional, [call, sent.with(arguments: [["lvar", "::Symbol"], ["int", "::Integer"]])]))
    assert_equal({ "item" => reason }, decide(method, [call, sent.with(spread: "splat")]))
    assert_equal({ "item" => reason }, decide(method, [call, sent.with(keywords: { "x" => "::Integer" })]))
    unbound = call("method", [["lvar", "::Symbol"]], line: 6, reached: ["::Object#method"], receiver: "lvar", receiver_type: "untyped")
    assert_match(/names its method at run time/, decide(method, [call, unbound]).fetch("item"), "a method object takes its arguments later")
    dynamic = P::Name.new(path: PATH, line: 8, owner: "::Crate", name: nil, how: "dynamic", passes: 0, around: [])
    assert_equal({ "item" => "::Integer" }, decide(method, [call], [dynamic]))
    assert_match(/names the method it calls at run time/, decide(method, [call], [dynamic.with(passes: nil)]).fetch("item"))
  end

  # Each runs a private method of any object, from the class of another.
  def test_a_call_of_a_library_that_sends_a_name_opens_the_method
    typed = ->(line) { decide(method, [call], P.names_in(PATH, "class Other\n  def go(held, name, memo) = #{line}\nend\n")).fetch("item") }
    ["held.enum_for(name, memo)", "held.enum_for(name).each(memo) {}", "held.to_enum(name)", "define_method(:walk) { to_enum(__method__) }", "send_action(name, memo)", "assert_operator(held, name, memo)", "RubyVM::InstructionSequence.compile(name).eval", "def_delegator(:@held, name, :other)",
     "def_single_delegator(:@held, name, :other)", "def_single_delegators(:@held, *name)", "single_delegate([name] => :@held)",
     ":enum_for.to_proc.call(held, name, memo)", "held.method(:enum_for).call(name, memo)", "Kernel.instance_method(:to_enum).bind_call(held, name, memo)", "held.send(:enum_for, name, memo)"].each do |line|
      assert_equal "a call at #{PATH}:2 names the method it calls at run time, so sigfactory leaves its parameters untyped", typed.(line), line
    end
    assert_match(/names the method it calls at run time/, decide(method, [call], P.names_in(PATH, "class Object\n  alias walk to_enum\nend\n")).fetch("item"))
    assert_match(/\A:.* names it/, decide(method, [call], P.names_in(PATH, "class Other\n  def #{method.name}(item = 2) = to_enum(__method__).each(1)\nend\n")).fetch("item"))
    ["to_enum(__method__)", "held.enum_for(:each, memo)", "p(delegate: held)", "send_action(name)", "assert_operator(held, :<, memo)"].each { assert_equal "::Integer", typed.(_1), _1 }
  end

  # A library joins these names itself, so no text of the app spells them.
  def test_a_name_that_a_library_joins_opens_the_method
    typed = ->(name, names = [], parameters = [parameter("req", "item")]) { decide(method(name, parameters), [call(name, reached: ["::Crate##{name}"])], names).fetch("item") }
    assert_equal "a library may join the name carrier= and hand it a value, so sigfactory leaves its parameters untyped", typed.("carrier=")
    %w[after_paint before paint_around].each { assert_match(/\ARails may run #{_1} on an object given as a callback/, typed.(_1)) }
    assert_equal "::Integer", typed.("hereafter_paint")
    assert_equal "::Integer", typed.("held_attribute")
    affix = P.names_in("config/initializers/held.rb", "class Crate\n  attribute_method_prefix \"held_\"\nend\n")
    assert_equal "Rails makes a name of what the macro at config/initializers/held.rb:2 takes, and may call it by that, so sigfactory leaves its parameters untyped", typed.("held_attribute", affix)
    assert_equal "::Integer", typed.("stow", affix)
    assert_match(/\ADevise may run authenticate_admin! with options/, typed.("authenticate_admin!"))
  end

  # Rails calls these on any receiver, so a private one keeps its type.
  def test_a_name_that_a_library_joins_for_a_public_method_opens_it
    typed = ->(name, names = []) { P.public_opening(method(name), { name => [call(name, reached: ["::Crate##{name}"])] }, [], P::Names.new(names)) }
    assert_match(/\ARails may run crate_path for a link to a record/, typed.("crate_path"))
    nested = P.names_in("app/models/nest.rb", "class Nest\n  accepts_nested_attributes_for :keeper\nend\n")
    assert_match(%r{\Aaccepts_nested_attributes_for at app/models/nest.rb:2 may run build_keeper}, typed.("build_keeper", nested))
    secret = P.names_in("app/models/locker.rb", "Locker.authenticate_by(pin: pin)\n")
    assert_match(/\Aauthenticate_by at .* may run authenticate_pin/, typed.("authenticate_pin", secret))
    [["build_keeper", secret], ["authenticate_pin", nested], ["pack", nested]].each { |name, names| assert_nil typed.(name, names), name }
    ["crate_path", "build_keeper"].each { assert_equal({ "item" => "::Integer" }, decide(method(_1), [call(_1, reached: ["::Crate##{_1}"])], nested)) }
  end

  # What runs a method with no argument passes it no value: an optional
  # parameter takes its default, and a rest holds nothing.
  def test_a_run_with_no_argument_adds_the_default_alone
    sent = call("public_send", [["lvar", "::String"]], line: 6, reached: ["::Kernel#public_send"], receiver: "lvar", receiver_type: "untyped")
    optional = method("stow", [parameter("opt", "item")])
    type = ->(method, calls, names = [], defaults = {}) { P.decide_public([method], calls, names, {}, defaults:).first&.type }
    known = { ["::Crate", "stow", "item"] => "nil" }
    assert_equal "::Integer | nil", type.(optional, [call, sent], [], known)
    assert_nil type.(optional, [call, sent])
    assert_nil type.(optional, [call, sent.with(arguments: [["lvar", "::String"], ["str", "::String"]])], [], known)
    rest = method("stow", [parameter("rest", "items")])
    assert_equal "::Integer", type.(rest, [call, sent])
    assert_nil type.(rest, [call, sent.with(spread: "splat")])
    partly = ->(passes) { [P::Name.new(path: PATH, line: 8, owner: nil, name: "st\0", how: "partly", passes: passes, around: [])] }
    assert_equal "::Integer", type.(rest, [call], partly.(0))
    [1, nil].each { |passes| assert_nil type.(rest, [call], partly.(passes)) }
    ["Shelf.new.public_send(:stow, 1)", "Shelf.new.method(:stow)"].each { |line| assert_nil type.(rest, [call], P.names_in(PATH, line)), line }
    # A rule that asks whether it sees every run still sees none of these.
    assert_empty P.seen([rest], [call(receiver: nil), sent], [], {})
  end

  # RSpec joins `heavy?` from be_heavy, so no text holds the name.
  def test_a_matcher_of_rspec_opens_the_predicate_it_calls
    why = lambda do |name, text, required: true|
      method = method(name, [parameter(required ? "req" : "opt", "item")])
      P.public_opening(method, { name => [call(name, reached: ["::Crate##{name}"])] }, [], P::Names.new(P.names_in("spec/crate_spec.rb", text)))
    end
    ["be_heavy(\"x\")", "be_heavy \"x\"", "be_a_heavy(1)", "be_an_heavy(1)", "to(be_heavy(\n1))", "be_heavy(*all)", "define_negated_matcher(:be_light, :be_heavy)", "send(\"be_heavy\", 1)"].each do |text|
      assert_match(%r{\Aa matcher at spec/crate_spec.rb:1 may run heavy\?}, why.("heavy?", text).to_s, text)
    end
    assert_match(/may run weighs\?/, why.("weighs?", "be_weigh(1)").to_s)
    assert_match(/may run has_lid\?/, why.("has_lid?", "have_lid(1)").to_s)
    ["to be_heavy", "to(be_heavy)", "be_heavy.and(be_light)"].each do |text|
      assert_nil why.("heavy?", text), text
      assert_nil why.("heavy?", text, required: false), text
    end
    assert_nil why.("lid?", "have_lid(1)")
  end
end
