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
        Probe.write(outside, "entry.rb", "def go\n  require_relative \"late\"\nend\n")
        Probe.write(outside, "late.rb", "def went(box) = box.class.pick_a_side(box, :left)\n")
        Probe.write(outside, "other.rb", "def gone(box) = box.class.pick_a_side(box, :right)\n")
        Probe.write(root, "app/box.rb", "require #{File.join(outside, "entry").inspect}\nBox.pick_a_side(1, :own)\n")
        assert_equal({ "Box.pick_a_side" => [[nil, "left"]] }, Sigfactory::Reflect.library_calls(["Box.pick_a_side"], root))
      end
    end
    assert_empty Sigfactory::Reflect.library_calls([], Dir.pwd)
  end
end
