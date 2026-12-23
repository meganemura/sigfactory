# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/given_names"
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

  # A name in a file apart counts only where that file mentions the class.
  def test_a_file_apart
    texts = { "page.rb" => PAGE, "calls.rb" => CALLS }
    assert_equal ["page.rb"], held(texts, { "bin/task.rb" => "say(:load)\n" }).keys
    assert_empty held(texts, { "bin/task.rb" => "Page.send(:load, rows, side, 2)\n" })
    assert_empty held(texts, { "bin/task.rb" => "Page.load(rows, side, 2)\n" })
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
