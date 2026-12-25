# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"

# Which blocks run with the self around them, and which objects a write of an
# instance variable can land on. The run-time side is test/probes/write-reach.
class BlockSelfTest < Minitest::Test
  BlockSelf = Sigfactory::BlockSelf
  Outline = Sigfactory::Outline

  def call(name, reached, line: 1, kind: "typed")
    Sigfactory::Parameters::Call.new(path: "lib/a.rb", line:, name:, kind:, receiver: nil, receiver_type: nil, reached:, arguments: [], keywords: {}, spread: nil)
  end

  def kept(text, calls, held: [], doubted: [], yielding: [])
    BlockSelf.kept({ "lib/a.rb" => BlockSelf.sites(text) }, calls, held.to_set, doubted.to_set, yielding: yielding.to_set).fetch("lib/a.rb", Set.new).size
  end

  def test_only_a_block_that_writes_a_variable_is_a_site
    assert_equal ["each"], BlockSelf.sites("list.each { @x = 1 }").map(&:name)
    assert_empty BlockSelf.sites("list.each { @x }")
    assert_empty BlockSelf.sites("list.each { class Box; def fill = @x = 1; end }")
    assert_empty BlockSelf.sites("a.each { @x = 1 }; b.each { @y = 1 }"), "the checker's line does not tell two calls of a name apart"
  end

  def test_a_block_is_kept_where_every_method_reached_yields
    text = "list.each { @x = 1 }"
    assert_equal 1, kept(text, [call("each", ["::Array#each"])])
    assert_equal 1, kept(text, [call("each", ["::Array#each", "::Hash#each"])])
    assert_equal 1, kept(text, [call("each", ["::Shelf#each"])], yielding: ["Shelf#each"])
    assert_equal 0, kept(text, [call("each", ["::Array#each", "::Shelf#each"])])
    assert_equal 0, kept(text, [call("each", ["::Array#each"]), call("each", ["::Shelf#each"])])
    assert_equal 0, kept(text, [])
    assert_equal 0, kept(text, [call("each", ["::Array#each"], kind: "untyped")])
    assert_equal 0, kept(text, [call("each", [])])
  end

  def test_a_method_of_ruby_that_another_body_may_answer_keeps_no_block
    text = "list.each { @x = 1 }"
    reached = [call("each", ["::Array#each"])]
    assert_equal 0, kept(text, reached, held: ["Array#each"])
    assert_equal 0, kept(text, reached, held: ["Array"])
    assert_equal 0, kept(text, reached, doubted: [["lib/a.rb", 1]])
  end

  def test_the_methods_that_change_self_or_give_the_block_back_are_not_listed
    ["::BasicObject#instance_eval", "::BasicObject#instance_exec", "::Module#class_eval", "::Module#define_method", "::Class.new", "::Struct.new",
     "::Hash.new", "::Kernel#proc", "::Kernel#lambda", "::Proc.new", "::Object#define_singleton_method"].each { refute BlockSelf.core?(_1, Set.new), _1 }
  end

  # Each listed method runs a block with the self that wrote it, as Ruby runs
  # it here: a list that names one that does not would type a wrong value.
  def test_ruby_runs_the_listed_methods_blocks_with_the_self_around_them
    samples = { "Array" => [[1, 2], [3, 4]], "Hash" => { a: 1, b: 2 }, "Enumerable" => [[1, 2], [3, 4]].each_entry, "Integer" => 2, "Kernel" => Object.new, "Thread::Mutex" => Mutex.new }
    arguments = { "each_with_object" => [[]], "each_slice" => [1], "each_cons" => [1], "upto" => [3], "downto" => [1], "zip" => [[1]], "fetch" => [9], "delete" => [9], "fill" => [], "merge" => [{ a: 2 }], "update" => [{ a: 2 }], "cycle" => [1], "inject" => [], "reduce" => [] }
    BlockSelf::CORE.each do |owner, names|
      sample = samples[owner] or next
      names.reject { %w[fork loop].include?(_1) }.each do |name|
        seen = []
        sample.clone.public_send(name, *arguments.fetch(name, [])) { |*| seen << self; name == "to_h" ? [1, 1] : 1 }
        assert_equal [self], seen.uniq, "#{owner}##{name}"
      end
    end
    loop { assert_instance_of BlockSelfTest, self; break }
    Thread.new { assert_instance_of BlockSelfTest, self }.join
  end

  def yielders(*texts)
    named = texts.each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] }
    BlockSelf.yielders(named, Sigfactory::Redefined.definitions(named)).to_a
  end

  def test_a_method_that_only_yields_keeps_the_self
    assert_equal ["Shelf#around"], yielders("class Shelf\n  def around\n    yield 1\n  end\nend\n")
    assert_equal ["Shelf.around"], yielders("class Shelf\n  def self.around = yield\nend\n")
  end

  def test_a_method_that_may_hand_its_block_on_is_no_yielder
    ["def around(&block) = yield", "def around(...) = yield", "def around\n    yield\n    super\n  end", "def around\n    yield\n    super()\n  end", "def around\n    yield\n    binding\n  end",
     "def around\n    yield\n    send(:other)\n  end", "def around = 1"].each { assert_empty yielders("class Shelf\n  #{_1}\nend\n"), _1 }
  end

  def test_a_yielder_with_a_second_definition_is_none
    shelf = "class Shelf\n  def around = yield\nend\n"
    ["class Low < Shelf\n  def around(&b) = instance_exec(&b)\nend\n", "module Over\n  def around(&b) = instance_exec(&b)\nend\n", "Shelf.define_method(:around) { 1 }\n",
     "Shelf.define_method(name) { 1 }\n", "Shelf.class_eval(text)\n"].each { assert_empty yielders(shelf, _1), _1 }
  end

  def test_a_write_by_a_computed_name_belongs_to_the_class_that_holds_it
    text = "module Yard\n  class Box\n    def store(name, value) = instance_variable_set(\"@\#{name}\", value)\n  end\nend\n"
    assert_equal [["::Yard::Box", nil, 3, "store"]], Outline.own_variable_sets(text).map { |owner, name, line, _, method| [owner, name, line, method] }
    assert_empty Outline.variable_sets(text)
  end

  def test_a_write_on_another_object_or_outside_a_class_reaches_every_class
    ["def store(name, value) = instance_variable_set(name, value)\n", "class Box\n  def store(other, name) = other.instance_variable_set(name, 1)\nend\n",
     "class Box\n  def self.store(name) = instance_variable_set(name, 1)\nend\n", "class Yard::Box\n  def store(name) = instance_variable_set(name, 1)\nend\n",
     "Box.class_eval do\n  def store(name) = instance_variable_set(name, 1)\nend\n", "class Box\n  def store(name) = tap { instance_variable_set(name, 1) }\nend\n"].each do |text|
      assert_equal [nil], Outline.variable_sets(text).map(&:first).uniq, text
    end
  end

  def lands?(reader, writer, **known) = Sigfactory::Receivers.lands?(hierarchy(**known), reader, writer)

  def hierarchy(parents: {}, modules: [], mixins: {}, open: [], views: [], lineages: {})
    Sigfactory::Receivers.hierarchy(parents:, modules: modules.to_set, mixins:, open: open.to_set, views: views.to_set, lineages:)
  end

  def test_a_write_lands_on_the_classes_that_share_its_objects
    parents = { "Box" => nil, "Lid" => "Box", "Jar" => nil }
    assert lands?("Box", "Lid", parents:)
    assert lands?("Lid", "Box", parents:)
    refute lands?("Jar", "Box", parents:)
    assert lands?("Jar", "Object", parents:)
    assert lands?("Jar", "Unknown", parents:)
    mixed = { parents:, modules: %w[Keeps Reads], mixins: { "Box" => ["Keeps"], "Jar" => ["Reads"] } }
    assert lands?("Lid", "Keeps", **mixed)
    refute lands?("Jar", "Keeps", **mixed)
    refute lands?("Reads", "Keeps", **mixed)
    assert lands?("Reads", "Jar", **mixed)
    refute lands?("Reads", "Box", **mixed), "a class that does not mix the module in"
    assert lands?("Keeps", "Lid", **mixed), "a class below the one that does"
    assert lands?("Reads", "Box", **mixed, open: ["Reads"])
    assert lands?("Reads", "Module", parents: { **parents, "Module" => "Object" }, modules: ["Reads"], mixins: { "Jar" => ["Reads"] }), "Jar may extend it"
    assert lands?("Jar", "Keeps", **mixed, open: ["Keeps"])
    assert lands?("Jar", "Alone", parents:, modules: ["Alone"])
  end

  def test_the_booted_app_says_what_stands_above_a_librarys_class
    parents = { "Order" => "ActiveRecord::Base", "OrdersController" => "ActionController::Base" }
    assert lands?("Order", "OrdersController", parents:)
    lineages = { "ActiveRecord::Base" => ["Object", "BasicObject"], "ActionController::Base" => ["ActionController::Metal", "Object", "BasicObject"] }
    refute lands?("Order", "OrdersController", parents:, lineages:)
    assert lands?("Order", "OrdersController", parents:, lineages: lineages.slice("ActiveRecord::Base"))
  end

  def test_a_view_takes_a_write_of_its_helpers_and_of_the_classes_above_it
    known = { parents: { "Box" => nil, "Form" => "ActionView::Base" }, modules: %w[Helps Keeps], mixins: { "Views::Orders" => ["Helps"], "Box" => ["Keeps"] },
              views: ["Views::Orders"], lineages: { "ActionView::Base" => ["Object", "BasicObject"] } }
    assert lands?("Views::Orders", "Helps", **known)
    refute lands?("Views::Orders", "Keeps", **known)
    refute lands?("Views::Orders", "Box", **known)
    assert lands?("Views::Orders", "Form", **known)
  end
  def test_a_value_that_a_block_of_a_test_may_change
    changed = ->(body) { Sigfactory::BlockSelf.changed(["class OrderTest < Base\n#{body}\nend\n"]).to_a }
    ["setup { @a << 1 }", "setup { @a[:b] = 1 }", "test(\"a\") { hand(@a) }", "test(\"a\") { [1].each { @a.push(_1) } }", "setup { @b = @a }", "setup { @a.first << 1 }", "setup { @a[:b] ||= 1 }"].each do |body|
      assert_equal ["@a"], changed.(body), body
    end
    ["setup { @a = [1] }", "setup { @a.size }", "test(\"a\") { assert_equal 1, @a.size }", "test(\"a\") { assert_equal [1], @a }", "setup { 1 if @a.empty? }", "def go = @a << 1", "build { @a << 1 }"].each do |body|
      assert_empty changed.(body), body
    end
  end

  def test_the_writes_of_blocks_that_run_on_the_test
    writes = lambda do |body|
      Sigfactory::BlockSelf.test_writes("class OrderTest < Base\n#{body}\nend\n").map { [_1.line, _1.call, _1.name] }
    end
    assert_equal [[2, 2, "setup"]], writes.("setup { @a = 1 }")
    assert_equal [[3, 2, "setup"], [4, 2, "setup"]], writes.("setup do\n@a, b = 1, 2\n[1].each { @c ||= _1 }\nend")
    assert_equal [[3, 2, "test"], [5, 4, "teardown"]], writes.("test \"a\" do\n@a = 1 end\nteardown do\n@a = nil end")
    # Each of these runs on another object, or may.
    ["Order.setup { @a = 1 }", "build { @a = 1 }", "if odd?\nsetup { @a = 1 }\nend", "included do\nsetup { @a = 1 }\nend", "def go\nsetup { @a = 1 }\nend",
     "setup(@a = 1) { }", "setup do\ndef go = @a = 1\nend", "setup(&block)", "class << self\nsetup { @a = 1 }\nend"].each { |body| assert_empty writes.(body), body }
    assert_empty Sigfactory::BlockSelf.test_writes("setup { @a = 1 }\nmodule Shared\nsetup { @a = 1 }\nend\n")
    # The checker gives a write by its line, and the block's others go with it.
    assert_empty writes.("setup do\n@a = 1\n@b = 2 end; build { @c = 1 }")
  end

  def test_a_block_runs_on_the_test_where_each_call_reached_rails
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "setup", kind: "typed", reached: ["::ActiveSupport::TestCase.setup"], receiver: nil, receiver_type: nil, arguments: [], keywords: {}, spread: nil)
    assert Sigfactory::BlockSelf.on_test?([call, call])
    [[], [call.with(kind: "untyped")], [call.with(reached: [])], [call, call.with(reached: ["::LoudTest.setup"])], [call.with(reached: [*call.reached, "::Object.setup"])]].each { refute Sigfactory::BlockSelf.on_test?(_1) }
    sites = { "a.rb" => Sigfactory::BlockSelf.sites("class A\n  setup { @a = 1 }\nend\n") }
    place = Set[["a.rb", 2, "setup"]]
    assert_equal({ "a.rb" => Set[16] }, Sigfactory::BlockSelf.kept(sites, [call], Set.new, Set.new, tests: place))
    assert_empty Sigfactory::BlockSelf.kept(sites, [call], Set.new, Set.new)
    assert_empty Sigfactory::BlockSelf.kept(sites, [call], Set.new, Set[["a.rb", 2]], tests: place)
  end

  # What a text writes in the body of a library's class is on each class of
  # the project below it.
  def test_the_variables_that_the_texts_write_in_a_librarys_class
    library = ->(name) { %w[ActiveSupport ActiveSupport::TestCase].include?(name) }
    writes = ->(text) { Sigfactory::BlockSelf.library_writes({ "a.rb" => text }, library).keys }
    one = [["::ActiveSupport::TestCase", "@one"]]

    ["class ActiveSupport::TestCase\n  setup { @one = 1 }\nend", "class ::ActiveSupport::TestCase\n  def go = @one ||= 1\nend", "module ActiveSupport\n  class TestCase\n    setup { @one, two = 1, 2 }\n  end\nend",
     "module Shop\n  class ActiveSupport::TestCase\n    setup { @one = 1 }\n  end\nend", "ActiveSupport::TestCase.class_eval { setup { @one = 1 } }", "module ActiveSupport\n  TestCase.class_exec(1) { @one += _1 }\nend"].each { |text| assert_equal one, writes.(text), text }
    ["class Card\n  def go = @one = 1\nend", "class CardTest < ActiveSupport::TestCase\n  setup { @one = 1 }\nend", "module Shop\n  class ActiveSupport\n    def go = @one = 1\n  end\nend", "class ActiveSupport::TestCase\n  def go = @one\nend"].each { |text| assert_empty writes.(text), text }
  end
end
