# frozen_string_literal: true

require "test_helper"
require "sigfactory/replaced_calls"

class ReplacedCallsTest < Minitest::Test
  LIBRARY = %w[Array Integer Kernel Object].freeze

  def call(name, line, reached, path: "a.rb")
    Sigfactory::Parameters::Call.new(path:, line:, name:, kind: "typed", receiver: "lvar", receiver_type: "::Array[::Integer]",
                                     reached:, arguments: [], keywords: {}, spread: nil)
  end

  def affected(source, *calls, modules: %w[Loud], others: {})
    texts = { "a.rb" => source }
    Sigfactory::ReplacedCalls.new(texts.merge(others), texts, Sigfactory::Receivers.hierarchy(parents: {}, modules: modules.to_set, mixins: {}), ->(name) { LIBRARY.include?(name) }).affected(calls)
  end

  BOX = <<~RUBY
    class Box
      def go
        n = [1].count
        n
      end
      def other = 1
      TOTAL = [1].count
    end
  RUBY
  COUNT = ["count", 3, ["::Array#count"]].freeze

  def test_a_def_on_a_library_class_holds_the_def_that_calls_it
    reasons, lines = affected("#{BOX}class Array\n  def count = 7\nend\n", call(*COUNT))

    assert_equal({ ["a.rb", 2] => "def at a.rb:10 may answer `count` on line 3 in place of the method the checker reads" }, reasons)
    assert_equal [2, 3, 4, 5], lines.map(&:last).sort
  end

  # The object of a struct runs what Object and Struct define.
  def test_a_def_of_a_class_made_from_nothing_answers_what_every_object_runs
    row = "ROW = Struct.new(:id) { def count = 7 }\n"
    ["class Object\n  def go = count\nend\n", "class Struct\n  def go = count\nend\n", "def go\n  count\nend\n"].each do |text|
      assert_equal 1, affected("#{text}#{row}", call("count", 2, ["::Kernel#count"])).first.size, text
    end
    assert_empty affected("class Box\n  def go = count\nend\n#{row}", call("count", 2, ["::Kernel#count"])).first
  end

  # Zeitwerk runs the block before any code has the class, so a module that it
  # mixes in is in the ancestors that the booted app shows.
  def test_a_block_that_a_loader_runs_with_a_class_it_loaded_mixes_in_nothing_later
    mixed = lambda do |text, hooks, own = ""|
      texts = { "lib/loud.rb" => "module Loud\n  def go = 1\nend\n#{text}\n", "lib/own.rb" => own }
      Sigfactory::ReplacedCalls.new(texts, {}, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud].to_set, mixins: {}), ->(_) { false },
                                    booted: { ran: texts.keys.to_set, held: Set["Shelf"], named: Set["Shelf"], hooks:, holds: {} }).mixed
    end
    block = "Rails.autoloaders.once.on_load(\"Shop::Shelf\") { ::Shop::Shelf.prepend Loud }"
    known = { "Shop::Shelf" => "Shop::Shelf" }
    assert_equal Set[], mixed.(block, known)
    # A class that the boot did not load, and what is no such block.
    assert_equal Set["Loud"], mixed.(block, {})
    assert_equal Set["Loud"], mixed.(block, known, "class Loader\n  def on_load(name) = 1\nend\n")
    ["Rails.autoloaders.once.on_load(\"Shop::Shelf\") { ::Shop::Shelf.prepend Loud if late? }", "loader.on_load(\"Shop::Shelf\") { ::Shop::Shelf.prepend Loud }",
     "Rails.autoloaders.main.on_load(:\"Shop::Shelf\") { ::Shop::Shelf.prepend Loud }"].each { |text| assert_equal Set["Loud"], mixed.(text, known), text }
  end

  # RSpec's matcher of the name is what a spec expects.
  def test_an_include_of_a_spec_that_expects_nothing_mixes_the_module_in
    mixed = lambda do |text|
      texts = { "lib/loud.rb" => "module Loud\n  def go = 1\nend\n", "spec/shelf_spec.rb" => text }
      Sigfactory::ReplacedCalls.new(texts, {}, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud].to_set, mixins: {}), ->(_) { false },
                                    booted: { ran: Set["lib/loud.rb"], held: Set["Shelf"], named: Set["Shelf"], hooks: {}, holds: {} }).mixed
    end
    ["RSpec.describe Shelf do\n  it do\n    all.each { |one| expect(one).to include(Loud) }\n    expect(all).not_to be_empty.and(include([Loud]))\n  end\nend", "module Asks\n  def go = is_expected.to(include(Loud))\nend"].each { |text| assert_equal Set[], mixed.(text), text }
    ["class Shelf\n  include Loud\nend", "Shelf.class_eval { include Loud }", "it { Class.new(Shelf) { include Loud } }", "class Shelf\n  expect(1).to(include(Loud))\nend"].each { |text| assert_equal Set["Loud"], mixed.(text), text }
  end

  # The facts say what a class of a library holds, and nothing of an object.
  def test_a_module_that_the_boot_gave_to_a_class_it_names_is_on_no_other_object
    given = lambda do |text|
      texts = { "lib/loud.rb" => "module Loud\n  def go = 1\nend\n#{text}\n" }
      Sigfactory::ReplacedCalls.new(texts, {}, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud].to_set, mixins: {}), ->(_) { false },
                                    booted: { ran: texts.keys.to_set, held: Set["Shelf"], named: Set["Kit::Shelf"], hooks: {}, holds: {} }).given
    end
    assert_equal Set[], given.("::Kit::Shelf.include Loud")
    ["Shelf.include Loud", "Other::Shelf.include Loud", "shelf.extend(Loud)", "def late = Kit::Shelf.include(Loud)"].each { |text| assert_equal Set["Loud"], given.(text), text }
  end

  # What nothing reads holds the lines of its own statement alone.
  def test_a_call_whose_value_goes_nowhere_holds_its_statement
    source = "class Box\n  def go\n    7.count(\n      2\n    )\n    n = 1\n    n\n  end\nend\nclass Integer\n  def count = 7\nend\n"
    count = call("count", 3, ["::Integer#count"]).with(receiver_type: "::Integer", arguments: [["2", "::Integer"]])
    assert_equal [{}, Set[["a.rb", 3], ["a.rb", 4], ["a.rb", 5]]], affected(source, count)
    assert_equal [["a.rb", 2]], affected(source.sub("7.count(", "x = 7.count("), count).first.keys
    hold = ->(call, **more) { Sigfactory::ReplacedCalls.new({ "a.rb" => source }, { "a.rb" => source }, Sigfactory::Receivers.hierarchy(parents: {}, modules: Set.new, mixins: {}), ->(name) { LIBRARY.include?(name) }, **more).affected([call]).first.keys }
    assert_empty hold.(count)
    # A signature may say more of the call than what it gives.
    assert_equal [["a.rb", 2]], hold.(count, readers: Set["::Integer#count"])
    assert_equal [["a.rb", 2]], hold.(count, stops: Set[:count])
    # The other body may put a value in what it is handed, or in its own list.
    [{ receiver_type: "::Array[::Integer]" }, { arguments: [["2", "::Integer"], ["xs", "[::Integer]"]] }, { keywords: { "of" => "{ a: ::Integer }" } }, { spread: "a splat" },
     { receiver: nil, receiver_type: nil, reached: ["::Array#count"] }].each { |held| assert_equal [["a.rb", 2]], hold.(count.with(**held)), held.inspect }
    # A reader of the project's own changes nothing, as sigfactory says.
    reader = ["::Kit#count"]
    assert_equal [["a.rb", 2]], hold.(count.with(reached: ["::Integer#count", *reader], arguments: []))
  end

  # A body of a class below the type holds the def the same way, whatever
  # the texts define on the library's own classes.
  def test_what_may_give_a_name_to_a_list
    given = lambda do |text, name|
      Sigfactory::ReplacedCalls.new({ "a.rb" => text }, {}, Sigfactory::Receivers.hierarchy(parents: {}, modules: Set["Loud"], mixins: {}), ->(owner) { LIBRARY.include?(owner) }).on_library?(name)
    end

    ["class Box\n  def note = 1\nend\n", "room = Box.new\nroom.define_singleton_method(:note) { 1 }\n", "def add(room, name) = room.define_singleton_method(name) { 1 }\n"].each { |text| refute given.(text, "note"), text }
    ["def add(kind, name) = kind.define_method(name) { 1 }\n", "Array.define_method(%w[no te].join) { 1 }\n", "class Array\n  def note = 1\nend\n", "class Object\n  def note = 1\nend\n", "def note = 1\n", "Array.define_method(:note) { 1 }\n", "module Loud\n  def note = 1\nend\nArray.include(Loud)\n", "class Array\n  def method_missing(name) = 1\nend\n",
     "class Array\n  NAMES.each { |name| define_method(name) { 1 } }\nend\n"].each { |text| assert given.(text, "note"), text }
  end

  def test_a_call_that_a_class_below_answers_holds_its_def
    texts = { "a.rb" => BOX }
    calls = Sigfactory::ReplacedCalls.new(texts, texts, Sigfactory::Receivers.hierarchy(parents: {}, modules: Set.new, mixins: {}), ->(name) { LIBRARY.include?(name) })
    reasons, lines = calls.affected([call(*COUNT)], below: [["a.rb", 3, "count", "Crate#count"]])

    assert_equal({ ["a.rb", 2] => "Crate#count may answer `count` on line 3 in place of the method the checker reads" }, reasons)
    assert_equal [2, 3, 4, 5], lines.map(&:last).sort
    assert_equal [{}, Set.new], calls.affected([call(*COUNT)])
  end

  def test_each_way_that_gives_a_library_object_the_name
    ["class Array\n  alias count size\nend", "Array.define_method(:count) { 7 }", "module M\n  refine(Array) { def count = 7 }\nend",
     "module Loud\n  def count = 7\nend\nArray.prepend(Loud)", "module Loud\n  def count = 7\nend\ndef f(x) = x.extend(Loud)",
     "ITEMS = [1]\ndef ITEMS.count = 7", "ITEMS = [1]\nclass << ITEMS\n  def count = 7\nend", "def f\n  xs = [1]\n  def xs.count = 7\nend",
     "Till = Class.new(Array) do\n  def count = 7\nend", "Till = Struct.new(:a) do\n  def a.count = 7\nend",
     "class Integer\n  include Loud\nend\nmodule Loud\n  def count = 7\nend"].each do |way|
      assert_equal [["a.rb", 2]], affected("#{BOX}#{way}\n", call(*COUNT)).first.keys, way
    end
  end

  def test_a_definition_that_reaches_no_library_object_holds_nothing
    ["class Till\n  def count = 7\nend", "module Loud\n  def count = 7\nend\nclass Till\n  include Loud\nend", "class Array\n  def total = 7\nend",
     "Till = Struct.new(:a) do\n  def count = 7\nend", "Till = Class.new do\n  def self.count = 7\nend",
     "module Loud\n  def self.count = 7\nend\nArray.include(Loud)"].each do |way|
      assert_empty affected("#{BOX}#{way}\n", call(*COUNT)).first, way
    end
  end

  # A module that extends itself, or that only the project's own class
  # includes, is on no other object, whatever is handed on beside it.
  def test_a_module_counts_only_where_the_texts_hand_it_on
    texts = "module Loud\n  extend self\n  def count = 7\nend\nmodule Quiet\nend\n"

    assert_empty affected("#{BOX}#{texts}Array.prepend(Quiet)\n", call(*COUNT), modules: %w[Loud Quiet]).first
    assert_equal [["a.rb", 2]], affected("#{BOX}#{texts}Array.prepend(Loud)\n", call(*COUNT), modules: %w[Loud Quiet]).first.keys
  end

  # A concern puts its ClassMethods on each class that includes it.
  def test_the_class_methods_of_a_concern_go_where_the_concern_does
    texts = "module Loud\n  module ClassMethods\n    def count = 7\n  end\nend\nmodule Quiet\nend\n"

    assert_equal [["a.rb", 2]], affected("#{BOX}#{texts}Array.include(Loud)\n", call(*COUNT), modules: %w[Loud Loud::ClassMethods Quiet]).first.keys
    assert_empty affected("#{BOX}#{texts}Array.include(Quiet)\n", call(*COUNT), modules: %w[Loud Loud::ClassMethods Quiet]).first
    # The booted app shows no concern on another concern that includes it.
    ["include Loud", "included { include Loud }", "include(*those)"].each do |line|
      wide = "module Wide\n  extend ActiveSupport::Concern\n  #{line}\nend\n"
      assert_equal [["a.rb", 2]], affected("#{BOX}#{texts}#{wide}Array.include(Wide)\n", call(*COUNT), modules: %w[Loud Loud::ClassMethods Quiet Wide]).first.keys, line
    end
  end

  def test_a_call_that_reaches_the_projects_own_method_holds_nothing
    assert_empty affected("#{BOX}class Array\n  def count = 7\nend\n", call("count", 3, ["::Till#count"])).first
  end

  def test_a_text_the_checker_does_not_read_counts
    reasons, = affected(BOX, call(*COUNT), others: { "config/core.rb" => "class Array\n  def count = 7\nend\n" })

    assert_equal [["a.rb", 2]], reasons.keys
  end

  def test_outside_a_def_the_statement_is_held_and_the_file_where_it_has_a_local
    text = "#{BOX}class Array\n  def count = 7\nend\n"
    reasons, lines = affected(text, call("count", 7, ["::Array#count"]))

    assert_empty reasons
    assert_equal [7], lines.map(&:last)
    _, lines = affected("#{text}total = 1\n", call("count", 7, ["::Array#count"]))
    assert_equal [1, 7, 8, 9, 11, 12], lines.map(&:last).sort
  end

  def test_a_module_mixed_in_while_the_code_runs_answers_for_any_class
    base = "class Box\n  def answer = 1\n  def go = answer\n  def late = self.class.include(Loud)\nend\n"
    held = ->(body, reached) { affected("#{base}#{body}", call("answer", 3, [reached])).first.keys }

    assert_equal [["a.rb", 3]], held.("module Loud\n  def answer = 7\nend\n", "::Box#answer")
    assert_empty held.("module Loud\n  def answer = 7\nend\n", "::Loud#answer")
    assert_empty held.("module Loud\n  def other = 7\nend\n", "::Box#answer")
    assert_empty held.("module Quiet\n  def answer = 7\nend\n", "::Box#answer")
  end

  # They narrow a value with no type by it as well, and a class below
  # BasicObject may answer it by method_missing.
  def test_a_test_of_a_value_with_no_type_counts
    ask = call("is_a?", 3, ["::Kernel#is_a?"]).with(kind: "untyped", receiver_type: "untyped", reached: [])
    ["def is_a?(other) = true", "def nil? = true"].each_with_index do |own, i|
      found = affected("class Box\n  #{own}\n  def go(x) = x.is_a?(String) ? x : 1\nend\n", ask).first.keys
      assert_equal i.zero? ? [["a.rb", 3]] : [], found
    end
    bare = ->(up, name) { "class Box < #{up}\n  def #{name}(*) = true\n  def go(x) = x.is_a?(String) ? x : 1\nend\n" }
    assert_equal [["a.rb", 3]], affected(bare.("BasicObject", "method_missing"), ask).first.keys
    assert_empty affected(bare.("BasicObject", "other"), ask).first
    assert_empty affected(bare.("Object", "method_missing"), ask).first
  end

  # A module's call on self reaches the class that holds the module, and a
  # class made from nothing holds what its block, a class below it, or code
  # that takes it mixes in.
  def test_a_def_of_a_made_class_answers_for_the_modules_it_holds
    helper = "module Money\n  def note\n    [1].count\n  end\nend\n"
    own = "def count = 7"
    held = ->(rest, **more) { affected("#{helper}#{rest}\n", call(*COUNT), modules: %w[Money], **more).first.keys }
    ["Pin = Class.new do\n  include Money\n  #{own}\nend", "def go\n  kind = Struct.new(:a) do\n    #{own}\n  end\n  kind.include(Money)\nend",
     "def go(kind)\n  Class.new do\n    include kind\n    #{own}\n  end\nend", "Pin = Struct.new(:a) do\n  #{own}\nend\nTop = Class.new(Pin) { include Money }"].each do |rest|
      assert_includes held.(rest), ["a.rb", 2], rest
    end
    ["Pin = Struct.new(:a) do\n  #{own}\nend", "Pin = Class.new do\n  include Comparable\n  #{own}\nend", "Pin = Class.new do\n  include Money\n  def size = 7\nend"].each do |rest|
      assert_empty held.(rest), rest
    end
  end

  def test_a_class_below_a_made_class_holds_modules_by_its_name
    source = "module Money\n  def note\n    [1].count\n  end\nend\nclass Top < Struct.new(:a) { def count = 7 }\nend\nclass Pin < Top\nend\n"
    held = lambda do |mixins|
      hierarchy = Sigfactory::Receivers.hierarchy(parents: {}, modules: Set["Money"], mixins:)
      Sigfactory::ReplacedCalls.new({ "a.rb" => source }, { "a.rb" => source }, hierarchy, ->(name) { LIBRARY.include?(name) }).affected([call(*COUNT)]).first.keys
    end
    assert_equal [["a.rb", 2]], held.({ "Pin" => ["Money"] })
    assert_empty held.({ "Other" => ["Money"] })
  end

  # The object may answer a call on self with what no def of its class shows.
  # What the known holders of a module answer says nothing of an object that
  # code hands the module to, or that holds a module of Ruby's own.
  def test_a_module_that_objects_out_of_sight_may_hold
    unseen = lambda do |code, name, library: false|
      texts = { "a.rb" => code }
      Sigfactory::ReplacedCalls.new(texts, texts, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud Quiet].to_set, mixins: { "Quiet" => %w[Loud] }), ->(each) { LIBRARY.include?(each) }).held_unseen?(name, library)
    end
    handing = "class Run\n  def go(kind) = kind.include(Quiet)\nend"

    assert unseen.(handing, "Quiet")
    assert unseen.(handing, "Loud")
    assert unseen.(handing, "Quiet::ClassMethods")
    assert unseen.("class Run\n  def go(kind, mod) = kind.include(mod)\nend", "Loud")
    assert unseen.("class Box\nend", "Comparable", library: true)
    refute unseen.("class Box\n  include Quiet\nend", "Quiet")
    refute unseen.(handing, "Run")
  end

  # The booted app shows what a class it names mixes in, also where the facts
  # do not say that the boot ran the file, as one that code loads by its path.
  def test_a_module_that_the_booted_app_shows_on_the_class_a_text_names_is_in_sight
    unseen = lambda do |code, on: { false => %w[Loud], true => %w[Loud] }, more: {}|
      texts = { "a.rb" => code }
      booted = { ran: Set.new, held: Set["Errors"], named: Set["Kit::Errors", "Card"], hooks: {}, holds: { "Kit::Errors" => on, "Card" => { false => [], true => [] } }.merge(more) }
      Sigfactory::ReplacedCalls.new(texts, texts, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud].to_set, mixins: {}), ->(each) { LIBRARY.include?(each) }, booted:).held_unseen?("Loud", false)
    end
    on_class = ["Kit::Errors.include Loud", "Kit::Errors.singleton_class.prepend Loud", "Kit::Errors.extend(Loud)", "Errors.include(Loud)", "def go = Kit::Errors.include(Loud)", "class Kit::Errors\n  include Loud\nend"]
    on_class.each { |code| refute unseen.(code), code }
    on_class.each { |code| assert unseen.(code, on: { false => [], true => [] }), code }
    ["Card.include(Loud)", "def go(errors) = errors.extend(Loud)", "Errors = Card.new\nErrors.extend(Loud)", "card.singleton_class.prepend(Loud)", "run { include Loud }", "Kit::Errors.send(:include, Loud)",
     "Kit::Errors.include(Loud)\nCard.include(Loud)", "Kit::Errors.include(pick)"].each { |code| assert unseen.(code), code }
    assert unseen.("Kit::Errors.extend(Loud)", on: { false => %w[Loud], true => [] }), "on its objects alone"
    assert unseen.("Errors.include(Loud)", more: { "Late::Errors" => { false => [], true => [] } }), "either of two classes"
  end

  def test_a_module_that_runs_on_an_object_of_a_made_class_is_given
    given = lambda do |code|
      texts = { "a.rb" => code }
      Sigfactory::ReplacedCalls.new(texts, texts, Sigfactory::Receivers.hierarchy(parents: {}, modules: %w[Loud Quiet].to_set, mixins: {}), ->(name) { LIBRARY.include?(name) }).given&.include?("Loud")
    end
    ["class Kit < Struct.new(:to_s)\n  include Loud\nend", "class Kit < Struct.new(:to_s)\nend\nclass Low < Kit\n  include Loud\nend", "Kit = Data.define(:to_s)\nclass Low < Kit\n  include Loud\nend",
     "class Kit < Struct.new(:to_s)\nend\nKit.include(Loud)", "class Kit < SimpleDelegator\n  include Loud\nend", "module Ref\n  refine(Card) { import_methods Loud }\nend",
     "module Loud\n  module_function :go\nend", "module Loud\n  module_function\nend", "Loud.send(:module_function, :go)"].each { assert given.(_1), _1 }
    ["class Kit < Struct.new(:to_s)\n  include Quiet\nend", "class Kit < Box\n  include Loud\nend", "module Ref\n  refine(Card) { import_methods Quiet }\nend", "module Quiet\n  module_function\nend"].each { refute given.(_1), _1 }
  end

  # The checkers give is_a? its type by the name, on any class.
  def test_is_a_counts_on_a_class_of_the_projects_own
    source = "class Box\n  def is_a?(other) = 7\n  def go = is_a?(Box)\nend\n"

    assert_equal [["a.rb", 3]], affected(source, call("is_a?", 3, ["::Box#is_a?"])).first.keys
  end

  # The checkers narrow by the answer, whichever class gives it.
  def test_an_own_answer_to_a_test_counts
    ["case n\n    when Box then n\n    end", "case n\n    in Box then n\n    end", "n => Box", "n in Box", "begin\n      f(n)\n    rescue Box => e\n      e\n    end"].each do |code|
      ["def self.===(other) = true", "define_singleton_method(:===) { |other| true }", "class << self\n    def ===(other) = true\n  end"].each do |own|
        assert_equal [["a.rb", 2]], affected("class Shelf\n  def go(n)\n    #{code}\n  end\nend\nclass Box\n  #{own}\nend\n").first.keys, "#{code} with #{own}"
      end
      assert_empty affected("class Shelf\n  def go(n)\n    #{code}\n  end\nend\nclass Box\n  def nil? = true\nend\n").first, code
    end
    { "nil?" => "n.nil?", "!" => "!n" }.each do |name, code|
      source = "class Shelf\n  def go(n) = #{code} ? n : 1\nend\nclass Box\n  def #{name} = true\nend\n"
      assert_equal [["a.rb", 2]], affected(source, call(name, 2, ["::Kernel##{name}"])).first.keys, code
    end
  end

  # The checker lists none of these calls.
  def test_a_call_that_ruby_makes_with_no_call_written
    { "n += 1" => "+", "x = [*n]" => "to_a", "a, b = n" => "to_ary", "n.map(&:count)" => "count", "f(&n)" => "to_proc", "n[0] -= 1" => "-",
      "for i in n do end" => "each" }.each do |code, name|
      source = "class Box\n  def go(n)\n    #{code}\n  end\nend\nclass Array\n  def #{name}(*) = 7\nend\n"

      assert_equal [["a.rb", 2]], affected(source).first.keys, code
    end
    ["`ls`", "%x(ls \#{n})"].each do |code|
      assert_equal [["a.rb", 2]], affected("class Box\n  def go(n)\n    #{code}\n  end\n  def `(text) = 7\nend\n").first.keys, code
      assert_empty affected("class Box\n  def go(n)\n    #{code}\n  end\nend\n").first, code
    end
  end

  def test_what_an_object_of_the_app_may_answer
    answers = lambda do |source|
      Sigfactory::ReplacedCalls.new({ "a.rb" => source }, {}, Sigfactory::Receivers.hierarchy(parents: {}, modules: Set.new, mixins: {}), ->(_) { false }).answers?("merge")
    end
    ["class Rows\n  def merge(more) = [more]\nend\n", "class Rows\n  def method_missing(*) = []\nend\n", "class Rows\n  define_method(:merge) { [] }\nend\n",
     "Array.define_method(%w[mer ge].join) { |_| self }\n", "def add(name) = Array.define_method(name) { |_| self }\n", "def add(name) = Array.alias_method(name, :append)\n", "def add(kind, name) = kind.define_method(name) { 1 }\n",
     "class Rows\n  define_method(NAME) { 1 }\nend\n"].each { |text| assert answers.call(text), text }
    # What the object it hands the name to answers is asked of that object.
    ["class Rows\n  def go = merge(1)\nend\n", "class Rows\n  delegate_missing_to :order\nend\n", "def go(rows, name) = rows.public_send(name)\n", "module Loud\n  def other = 1\nend\nString.prepend(Loud)\n",
     "module Loud\n  def add(name) = class_eval(\"def \#{name} = 1\")\nend\n"].each { |text| refute answers.call(text), text }
  end
end
