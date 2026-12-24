# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/names/given_names"
require "sigfactory/redefined"

# What the callers of a class method give it to send, and what the readers of
# a part of the texts make of it.
class GivenNamesTest < Minitest::Test
  PAGE = "class Page\n  def self.load(rows, side, size) = new(rows.public_send(side, size))\n  def initialize(rows) = @rows = rows\nend\n"
  BOX = "class Box\n  def x = 1\nend\n"
  CALLS = "Page.load(rows, :first, 2)\nPage.load(rows, :last, 2)\n"

  def names(texts, others = {}, unread = [], callers: Sigfactory::GivenNames.asked(texts.values).to_h { [_1, []] })
    trees = ->(each) { each.values.map { Prism.parse(_1).value } }
    Sigfactory::GivenNames.new(trees.(texts), unread, trees.(others), callers).sent(others.merge(texts))
  end

  def known(texts, libraries: [], **)
    Sigfactory::GivenNames::Known.new(sent: names(texts, **), libraries: libraries.to_set)
  end

  def held(texts, ...) = names(texts, ...).transform_values { |_, found| found.values }

  def test_every_caller_gives_a_symbol
    assert_equal({ "page.rb" => [%w[first last]] }, held({ "page.rb" => PAGE, "calls.rb" => CALLS }))
  end

  def test_a_caller_the_texts_do_not_settle
    ["Page.load(rows, side, 2)", "Page.load(rows, \"last\", 2)", "Page.load(*all)", "keep(Page)", "Page.send(name, 1)", "keep(Object.const_get(name))"].each do |call|
      assert_empty held({ "page.rb" => PAGE, "calls.rb" => "#{CALLS}#{call}\n" }), call
    end
    assert_empty held({ "page.rb" => PAGE, "calls.rb" => CALLS }, {}, ["Page.load(rows, side, 2)"])
    assert_empty held({ "page.rb" => PAGE })
  end

  # A library calls the method through an object of the class. Ruby raises on
  # a call that passes more or fewer arguments than the method takes.
  def test_what_the_calls_of_the_libraries_pass
    texts = { "page.rb" => PAGE, "calls.rb" => CALLS }
    assert_equal ["Page.load"], Sigfactory::GivenNames.asked(texts.values)
    assert_equal({ "page.rb" => [%w[first last]] }, held(texts, callers: { "Page.load" => [[], [nil], [nil, "x"], [nil, nil, nil, nil]] }))
    assert_equal({ "page.rb" => [%w[first last]] }, held(texts, callers: { "Page.load" => [[nil, "first", nil], [nil, "last", nil]] }))
    [[[nil, nil, nil]], [nil], [[nil, "last", nil], [nil, "take", nil]]].each { assert_empty held(texts, callers: { "Page.load" => _1 }), _1.inspect }
    # No one asked the libraries for this one.
    assert_empty held(texts, callers: {})
  end

  SHELF = <<~'APP'
    class ShelfTest < Kit::TestCase
      def test_all
        refused :first, "a"
        self.refused(:last, "b")
      end

      private

      def refused(side, name)
        Dir.mktmpdir { |dir| Kit::Rows.public_send(side, dir, name) }
      end
    end
  APP

  # An object travels to a library, which may run a private method of it by
  # the method's name alone.
  def test_a_private_method_of_an_object
    texts = { "shelf_test.rb" => SHELF }
    assert_equal ["Kit::TestCase?<ShelfTest#refused"], Sigfactory::GivenNames.asked(texts.values)
    assert_equal({ "shelf_test.rb" => [%w[first last]] }, held(texts))
    assert_equal({ "shelf_test.rb" => [%w[first last]] }, held({ "shelf_test.rb" => SHELF.sub("  private\n\n  def refused", "  private def refused") }))
    # A block's binding may write the parameter: the caller of `sent` says
    # whether some text can.
    trees = [Prism.parse(SHELF).value]
    assert_empty Sigfactory::GivenNames.new(trees, [], [], { "ShelfTest#refused" => [] }).sent(texts, blocks: false)
    # Calls that run no private method, or pass too little to this one.
    ["rows.public_send(name, 1, 2)", "rows.try(name, 1)", "rows.send(name)", "rows.map(&:size)", "def all(&block) = rows.each(&block)", "rows.map(&method(:label))", "row.public_send(\"#{name}=\", value)", "row.try(name)", "instance_delegate(%i[size] => :shelf)", "class Kit; private attr_reader(*names); end", "Kit.send(:public, :call, :fill)", "assert header[:private]", "Kit.send(:private, *names)", "[1].inject(0) { |sum, each| sum + each }", "test(\"refuses all\") { }", "assert_match \"private\", header", "erb.result(binding)"].each do |line|
      assert_equal ["shelf_test.rb"], held(texts.merge("more.rb" => line)).keys, line
    end
    assert_empty held(texts, callers: { "ShelfTest#refused" => [nil] })
    assert_empty held(texts, callers: { "ShelfTest#refused" => [[nil, "a"]] })
    assert_empty held(texts, callers: {})
    ["- refused side", "- eval \"\#{side}\"", "- eval \"$side\""].each { |unread| assert_empty held(texts, {}, [unread]), unread }
    assert_equal ["shelf_test.rb"], held(texts, {}, ["#!/bin/sh\nset -e\neval \"$(tool env)\"\n"]).keys
  end

  def test_a_caller_of_a_private_method_that_the_texts_do_not_settle
    ["refused(side, 1)", "refused(\"last\", 1)", "refused(*all)", "shelf.send(:refused, side, 1)", "shelf.send(name, 1)", "shelf.__send__(*all)", "eval(\"refused(side, 1)\")",
     "shelf.method(name)", "ShelfTest.instance_method(name)", "class ShelfTest; public :refused; end", "class ShelfTest; public(*names); end", "class ShelfTest; alias shown refused; end",
     "class ShelfTest; alias_method :shown, name; end", "ShelfTest.send(:public, *names)", "ShelfTest.__send__(\"public\", names)", "Kit.send(:define_method, :private) { }", "class ShelfTest; alias_method :shown, \"\#{name}\"; end", "class Other < ShelfTest; def refused(side, name) = super(:take, name); end", "shelf.to_enum(name, 1)", "delegate(*names, to: :shelf)",
     "class Module; def private(*) = nil; end", "Module.define_method(:private) { |*| }; define_method(:private) { }", "class Module; alias private public; end", "Module.send(:define_method, \"private\") { |*| }", "class Module; attr_reader \"private\"; end", "class Module; macro :private; end", "block.binding.local_variable_set(:side, 1)",
     "block.public_send(:binding)", "shelf.send(\"ref\#{name}\", 1, 2)",
     # The name goes to another call by a name.
     "shelf.send(:send, \"ref\#{name}\", 1, 2)", "shelf.public_send(:send, name, 1, 2)", "shelf.public_send(:send, \"ref\" \"used\", 1, 2)", "shelf.try(:send, name, 1)", "shelf.send(:method, \"ref\#{name}\")", "shelf.public_send(:method, name)",
     "shelf.method(:send)", "shelf.public_send(way, name)", "shelf.send(:enum_for, name, 1)", "ShelfTest.send(:send, :public, name)", "ShelfTest.method(:public)", ":send.to_proc.call(shelf, name, 1)",
     "hand(shelf, name, &:send)", "hand(shelf, name, &way)", "hand(shelf, name, &way.to_sym)", "hand(name, &shelf.method(:send))", "hand(shelf, &:\"ref\#{name}\")",
     "class Other < ShelfTest; define_method(name) { |*all| super(*all) }; end", "instance_delegate(%i[size] + names => :shelf)"].each do |line|
      assert_empty held({ "shelf_test.rb" => SHELF, "more.rb" => line }), line
      assert_empty held({ "shelf_test.rb" => SHELF }, { "more.rb" => line }), "apart: #{line}"
    end
  end

  # A text that puts a stand-in where the method was, names a method of a
  # test the same, or looks a key up runs no method with an argument.
  def test_a_symbol_that_runs_nothing_with_an_argument
    quiet = ["env[:refused]", "case env[:refused]&.context\nwhen 1 then 2\nend", "let(:refused) { double }", "allow(shelf).to receive(:refused) { raise Full }", "expect(shelf).not_to receive(:refused)", "expect(shelf).to have_received(:refused).with(:last, 1).twice",
             "allow(shelf).to receive(:refused).and_return(1)\nexpect(shelf).to receive(:sizes).and_wrap_original { |one, *all| one.call(*all) }", "class Agent; def receive(events) = events; end\nallow(shelf).to receive(:refused)"]
    quiet.each { |line| assert_equal ["shelf_test.rb"], held({ "shelf_test.rb" => SHELF }, { "more.rb" => line }).keys, line }
    ["env[:refused, name]", "hand(:refused)", "let(:refused)", "let(:refused, name) { 1 }", "shelf.let(:refused) { 1 }", "expect(shelf).to receive(:refused).and_wrap_original { |one, *| one.call(side, 1) }",
     "allow(shelf).to receive(:refused)\nstood = receive(:sizes)\nstood.and_wrap_original { |one, *| one.call(side, 1) }", "allow(shelf).to receive(:refused)\nstood.send(:and_wrap_original)", "receive(:refused)", "shelf.to receive(:refused)", "allow(shelf).to hand(:refused)",
     "def receive(name) = shelf.send(name, side, 1)\nallow(shelf).to receive(:refused)", "module Kit; def receive(name) = 1; end\nallow(shelf).to receive(:refused)", "def allow(shelf) = Kit.new(shelf)\nallow(shelf).to receive(:refused)", "class Kit; def let(name) = 1; end\nlet(:refused) { 1 }"].each do |line|
      assert_empty held({ "shelf_test.rb" => SHELF }, { "more.rb" => line }), line
    end
  end

  # Each send runs only what the callers of its method name, so none of the
  # two reaches the other method, and one that no caller settles reaches both.
  def test_sends_that_stand_on_each_other
    more = "class RackTest\n  def go = pushed(:shift, rows)\n\n  private\n\n  def pushed(side, all)\n    Kit::Rows.public_send(side, all)\n  end\nend\n"
    callers = { "ShelfTest#refused" => [], "RackTest#pushed" => [] }
    assert_equal %w[rack_test.rb shelf_test.rb], held({ "shelf_test.rb" => SHELF, "rack_test.rb" => more }, callers:).keys.sort
    [more.sub(":shift", "side"), more.sub(":shift", ":send"), more.sub(":shift", ":method")].each do |text|
      assert_empty held({ "shelf_test.rb" => SHELF, "rack_test.rb" => text }, callers:), text
    end
  end

  def test_a_method_that_is_not_private_or_may_write_the_parameter
    [["  private\n", "  private\n  public\n"], ["  private\n", ""], ["  private\n", "  private\n  public if Kit.open?\n"], ["  private\n", "  private\n  module_function\n"], ["  private\n", "  protected\n"], ["  private\n", "  private\n  send(:public)\n"], ["  private\n", "  private\n  __send__(\"public\")\n"], ["  private\n", "  private\n  method(:public).call\n"],
     ["  private\n", "  private\n  send(LEVEL)\n"], ["  private\n", "  private\n  %w[public].each { send(_1) }\n"], ["  private\n", "  private\n  eval(LEVEL)\n"],
     ["{ |dir| ", "{ |dir| side = dir; "], ["{ |dir| ", "{ |side| "], ["{ |dir| ", "{ |dir| binding.local_variable_set(:side, dir); "], ["{ |dir| ", "{ |dir| eval(dir); "], ["(side, name)\n", "(side, name = (side = 1))\n"]].each do |from, to|
      text = SHELF.sub(from, to)
      refute_equal SHELF, text
      assert_empty held({ "shelf_test.rb" => text }), to
    end
  end

  # The send calls the macro only where one of its names is the macro's, so
  # the string that the macro runs has the names that its callers give.
  def test_a_string_macro_beside_a_send_by_a_known_name
    macro = "class Pic\n  def self.mk(name, note)\n    class_eval \"def \#{name} = 1\"\n  end\n  mk :side, 1\nend\n"
    nameless = lambda do |shelf|
      texts = { "pic.rb" => macro, "shelf_test.rb" => shelf }
      Sigfactory::GivenNames.knowing(known(texts)) { Sigfactory::Redefined.definitions(texts).select { _1.names.nil? }.map(&:path).uniq }
    end
    assert_empty nameless.(SHELF)
    assert_equal ["pic.rb"], nameless.(SHELF.sub("refused :first", "refused :mk"))
    # One that is a send takes the name of what it runs next.
    ["refused :public_send", "refused side"].each { assert_equal ["pic.rb", "shelf_test.rb"], nameless.(SHELF.sub("refused :first", _1)).sort }
  end

  # A name in a file apart counts only where that file mentions the class.
  def test_a_file_apart
    texts = { "page.rb" => PAGE, "calls.rb" => CALLS }
    assert_equal ["page.rb"], held(texts, { "bin/task.rb" => "say(:load)\n" }).keys
    assert_empty held(texts, { "bin/task.rb" => "Page.send(:load, rows, side, 2)\n" })
    assert_empty held(texts, { "bin/task.rb" => "Page.load(rows, side, 2)\n" })
    # It may hand the name to a file that mentions the class and sends it.
    send = "def ask(name, ...) = Page.public_send(name, ...)\n"
    assert_empty held(texts, { "bin/task.rb" => "ask(:load, rows, side, 2)\n", "test/helper.rb" => send })
    assert_equal ["page.rb"], held(texts, { "bin/task.rb" => "say(:load)\n", "test/helper.rb" => "Page.load(rows, :last, 2)\n" }).keys
  end

  # The method may write its parameter by the name, where nothing in the
  # text says so.
  def test_a_method_that_may_write_the_parameter
    ["binding.local_variable_set(:side, name); rows.public_send(side, size)", "eval(code); rows.public_send(side, size)", "keep { size }; rows.public_send(side, size)",
     "side = name; rows.public_send(side, size)", "send(name); rows.public_send(side, size)", "method(:binding).call; rows.public_send(side, size)"].each do |body|
      text = "class Page\n  def self.load(rows, side, size)\n    #{body}\n  end\nend\n"
      assert_empty held({ "page.rb" => text, "calls.rb" => CALLS }), body
    end
    # A default runs in the method too.
    { "kept = nil" => 1, "kept: nil" => 1, "kept = binding.local_variable_set(:side, name)" => 0, "kept: eval(code)" => 0, "kept = keep { size }" => 0, "kept = (side = name)" => 0 }.each do |parameter, count|
      text = "class Page\n  def self.load(rows, side, size, #{parameter}) = rows.public_send(side, size)\nend\n"
      assert_equal count, held({ "page.rb" => text, "calls.rb" => CALLS }).size, parameter
    end
  end

  def test_the_readers_of_the_texts_take_the_names
    texts = { "box.rb" => BOX, "page.rb" => PAGE, "calls.rb" => CALLS }
    assert_equal [["box.rb", 2]], Sigfactory::Redefined.places(texts).keys.select { _1.first == "box.rb" }
    assert_equal ["page.rb:2"], Sigfactory::ClosedWorld.late_mixins(texts)
    Sigfactory::GivenNames.knowing(known(texts)) do
      assert_empty(Sigfactory::Redefined.places(texts).keys.select { _1.first == "box.rb" })
      assert_empty Sigfactory::ClosedWorld.late_mixins(texts)
      # The names are of that text at that path.
      moved = texts.merge("page.rb" => "#{PAGE}\n")
      assert_equal [["box.rb", 2]], Sigfactory::Redefined.places(moved).keys.select { _1.first == "box.rb" }
    end
    assert_same Sigfactory::GivenNames::NONE, Sigfactory::GivenNames.known
    refute_predicate Sigfactory::GivenNames, :whole?
  end

  def test_a_name_that_is_the_def_or_a_mixer_counts
    { ":x" => "box.rb", ":prepend" => "box.rb", ":define_method" => "box.rb" }.each do |name, path|
      texts = { "box.rb" => BOX, "page.rb" => PAGE, "calls.rb" => "Page.load(rows, #{name}, 2)\n" }
      Sigfactory::GivenNames.knowing(known(texts)) do
        found = Sigfactory::Redefined.places(texts).keys
        assert_equal name != ":x", found.include?([path, 2]), name
        assert_equal name == ":prepend", !Sigfactory::ClosedWorld.late_mixins(texts).empty?, name
      end
    end
  end

  # A module that a library holds has methods the texts do not show, though
  # a text of the app opens it again.
  def test_a_library_module_opened_again
    texts = { "box.rb" => BOX, "kit.rb" => "module Kit\n  def y = 1\nend\npick.prepend(Kit)\n" }
    Sigfactory::GivenNames.knowing(known(texts)) do
      assert_empty(Sigfactory::Redefined.places(texts).keys.select { _1.first == "box.rb" })
    end
    Sigfactory::GivenNames.knowing(known(texts, libraries: ["Kit"])) do
      assert_equal [["box.rb", 2]], Sigfactory::Redefined.places(texts).keys.select { _1.first == "box.rb" }
    end
  end
end
