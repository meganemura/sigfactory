# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/library_calls"
require "sigfactory/reflect"

# What the calls of a library's text pass to a class method of the app.
class LibraryCallsTest < Minitest::Test
  def passed(text) = Sigfactory::LibraryCalls.in(text, { "load" => ["Page"] }, Set["Object"]).fetch("load", [])

  def test_a_call_gives_the_symbols_it_writes_by_place
    { "x.load" => [[]], "x.class.load(rows, :last)" => [[nil, "last"]], "x&.load(rows, side)" => [[nil, nil]], "x.load rows, \"last\"" => [[nil, nil]],
      "x.send(:load, rows, :last)" => [[nil, "last"]], "x.try(\"load\", rows)" => [[nil]], "x.send(\"lo\#{y}\", rows)" => [[nil]],
      # Keywords are one more argument of a method that takes none.
      "x.load(rows, by: 1)" => [[nil], [nil, nil]] }.each { |text, found| assert_equal found, passed(text), text }
  end

  def test_a_call_that_may_pass_any_number
    ["x.load(*all)", "def go(...) = x.load(...)", "x.method(:load)", "x.map(&:load)", "x.class_eval(\"load(1)\")", "x.send(:load, *all)",
     "def load(*all)\n  all << 1\n  x.load(*all)\nend", "def load(row, *all) = x.load(*all)", "def load(row, *all) = x.load(1, *all)", "def load(*all) = x.load(*all, by: 1)"].each { assert_equal [nil], passed(_1), _1 }
  end

  # `send(:public_send, :load, row)` runs load with row.
  def test_a_name_that_one_send_hands_to_another
    { "x.send(:public_send, :load, rows, :last)" => [[nil, "last"]], "x.class.send(:__send__, :try, \"load\", :last)" => [["last"]], "x.send(*[:public_send, :load, rows])" => [[nil]],
      "x.send(:method, :load)" => [nil], "x.send(:class_eval, \"load(1)\")" => [nil], "x.send(:puts, :load)" => [],
      # The name that is computed may be a send's, which takes the next one.
      "x.send(name, :load, rows)" => [nil], "x.send(:public_send, name, :load)" => [nil], "x.send(name, rows)" => [] }.each { |text, found| assert_equal found, passed(text), text }
  end

  # A callable of a send, a macro, and a fold run the name where no call shows it.
  def test_a_name_that_runs_where_no_call_stands
    ["x.method(:public_send).call(:load, row)", "[[x, :load]].each(&:send)", "[x, :load].reduce(:public_send)", "Kernel.instance_method(:method).bind_call(x, :load)", "x.send(:method, :send).(\"load\")",
     "delegate :load, to: :page", "def_delegators :@page, :size, :load", "[x, rows].inject(:load)", "x.to_enum(:load, rows)"].each { assert_equal [nil], passed(_1), _1 }
    ["x.method(:public_send).call(name, row)", "x.respond_to?(:load)", "alias_method :read, :load", "Kernel.instance_method(:method).bind_call(x, name)\ngo([:load, row])", "rows.map(&:method)\ngo(:load)", "defaults :load, mode: 1", "delegate :size, to: :load"].each { assert_empty passed(_1), _1 }
  end

  # The name of a send may be a value for a while, and an eval's too.
  def test_a_send_that_the_text_holds_as_a_value
    ["op = :public_send\nx.send(op, :load, rows)", "op = :public_send\ngo(op, :load)", "OPS = %i[send try]\ngo(OPS.first, [:load, rows])", "go(\"public_\#{x}\", :load)", "op = :method\ngo(op).call(:load, rows)",
     "m = x.method(op)\nm.call(:load, rows)", "op = :class_eval\nx.send(op, \"load(1, 2)\")", "op = :\"public_\\x73end\"\ngo(op, :load)"].each { assert_equal [nil], passed(_1), _1 }
    assert_equal [[]], passed("op = :eval\ngo(op, 'load')")
    ["op = :public_send\nx.send(op, name, rows)", "op = :method\ngo(op, :load)", "op = :eval\ngo(op, :load)", "go(\"_\#{x}\", :load)", "go(\"\#{x}\", :load)", "send(:public_send, :size)\ngo(:load)"].each { assert_empty passed(_1), _1 }
  end

  # An escape in a literal gives a character of the name.
  def test_the_ways_a_text_writes_a_name
    ['"lo\x61d"', ':"l\157ad"', '"\u006coad"', '"\u{6c}oad"', '"\u{6C}\x6Fad"', '"\load"', '"lo" "ad"', "\"lo\" \\\n \"ad\"", "\"lo\\\nad\""].each { assert_equal [[nil, nil]], passed("x.send(#{_1}, rows, side)"), _1 }
    ['"lo\x62d"', '"lo", "ad"', '"\u{6d}oad"'].each { assert_empty passed("x.send(#{_1}, rows, side)"), _1 }
  end

  # A gem may call a send by a name that another gem gives it.
  def test_a_second_name_for_a_send
    assert_equal %i[hand made pass run send_action], Sigfactory::LibraryCalls.renames(["alias pass run\nalias send_action send\nalias_method :hand, :public_send", "alias_method(\"run\", \"__send__\")\nalias sent sender\nalias_method :send, :old_send\ndefine_method(:made, instance_method(:try))\ndefine_method(:other, instance_method(:size))"]).sort
    assert_equal [[nil, "last"]], Sigfactory::LibraryCalls.in("x.hand(:load, rows, :last)", { "load" => ["Page"] }, Set["Object"], %i[send hand]).fetch("load")
  end

  # The caller of such a def writes the arguments, and that call is read.
  def test_a_def_of_the_name_that_hands_on_what_it_takes
    ["def load(*all) = x.load(*all)", "def load(*) = x.load(*)", "def load(...) = x.load(...)", "def load(row, *all, **named) = x.load(row, *all, **named)"].each { assert_empty passed(_1), _1 }
  end

  # Self is the library's own, but in a block, on an object that only the run
  # knows, and in a class whose methods every class answers.
  def test_a_call_on_self_and_on_a_constant
    ["module Store; def go = load(1); end", "module Store; def self.go = load(1); end", "module Store; class << self; def go = load(1); end; end", "Store.load(1)", "download(1)", "x.loads(1)", "x.load = 1"].each { assert_empty passed(_1), _1 }
    ["load(1)", "class Object; def go = load(1); end", "module Store; def go = on { load(1) }; end", "module Store; def x.go = load(1); end", "module Store; class << x; def go = load(1); end; end", "Page.load(1)", "App::Page.load(1)"].each { assert_equal [[nil]], passed(_1), _1 }
  end

  def test_the_files_a_text_runs
    assert_equal [[:require, "a"], [:require_relative, "b"], [:autoload, "c"], [:load, "d.rb"]], Sigfactory::LibraryCalls.requires("require 'a'; require_relative 'b'; autoload :C, 'c'; load 'd.rb'; require name")
    assert_empty Sigfactory::LibraryCalls.requires("x = 1")
  end

  # A file outside the bundle counts where the app requires it, and where
  # such a file requires the next, loaded or not. The app's own calls are
  # GivenNames' to read.
  def test_the_files_of_a_booted_app
    Dir.mktmpdir do |outside|
      Dir.mktmpdir do |root|
        root = File.realpath(root)
        Probe.write(outside, "entry.rb", "def go\n  require_relative \"late\"\n  require_relative \"nested\"\nend\n")
        Probe.write(outside, "late.rb", "def went(box) = box.class.pick_a_side(box, :left)\n")
        Probe.write(outside, "nested.rb", "def goes(box) = box.class.send(:public_send, :pick_a_side, box, :nested)\n")
        Probe.write(outside, "other.rb", "def gone(box) = box.class.pick_a_side(box, :right)\n")
        Probe.write(root, "app/box.rb", "require #{File.join(outside, "entry").inspect}\nBox.pick_a_side(1, :own)\n")
        assert_equal({ "Box.pick_a_side" => [[nil, "left"], [nil, "nested"]] }, Sigfactory::Reflect.library_calls(["Box.pick_a_side"], root))
      end
    end
    assert_empty Sigfactory::Reflect.library_calls([], Dir.pwd)
  end
end
