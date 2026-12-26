# frozen_string_literal: true

require "test_helper"
require "sigfactory/library_objects"

# The `new` of a library's class that the checker holds untyped.
class LibraryObjectsTest < Minitest::Test
  HEAD = "json ||= JbuilderTemplate.new(self)\njson.name \"a\"\n"

  def built(text = HEAD, others = {}) = Sigfactory::LibraryObjects.built(["JbuilderTemplate"], { "a.jbuilder" => text }, others)

  def test_a_new_on_the_class
    assert_equal({ ["a.jbuilder", 1] => "singleton(::JbuilderTemplate)" }, built)
    assert_equal({ ["a.jbuilder", 1] => "singleton(::JbuilderTemplate)" }, built("::JbuilderTemplate.new(self)"))
  end

  def test_no_other_new
    assert_equal({}, built("Cart.new(self)\nx.new(1)\nJbuilderTemplate.build(self)\nOther::JbuilderTemplate.new(1)", { "a.rb" => "class Cart\nend\nmodule Other\nend" }))
    assert_equal({}, built("[JbuilderTemplate.new(self), Cart.new(1)]", { "a.rb" => "class Cart\nend" }))
  end

  def test_a_text_that_may_change_the_name_or_the_class
    [
      "JbuilderTemplate = Cart", "for JbuilderTemplate in [Cart] do end", "A, (B, JbuilderTemplate) = 1, [1, Cart]", "JbuilderTemplate \\\n  = Cart", "::JbuilderTemplate &&= Cart",
      "Object.class_eval(\"\\x4abuilderTemplate = Cart\")", "Object.class_eval(\"Jbuilder\" \"Template = Cart\")", "Object.class_eval(\"for Jbuilder\\x54emplate in [Cart] do end\")", "Object.class_eval(<<~CODE)\n  A, (B, JbuilderTemplate) = 1, [1, Cart]\nCODE",
      "JbuilderTemplate ||= Cart", "JbuilderTemplate, B = Cart, 1", "Object.const_set(name, Cart)", "Object.send(:remove_const, name)",
      "class JbuilderTemplate\n  def self.new(*) = Cart.new(1)\nend", "JbuilderTemplate.define_singleton_method(:new) { |*| Cart.new(1) }",
      "JbuilderTemplate.extend Making", "JbuilderTemplate.singleton_class.prepend Making",
      "class << JbuilderTemplate\n  def new(*) = Cart.new(1)\nend"
    ].each { |text| assert_equal({}, built(HEAD, { "config/a.rb" => text }), text) }
    refute_empty built(HEAD, { "composer.lock" => "{\"autoload\": {}}" })
    refute_empty built(HEAD, { "test/a.rb" => "# const_set\nstub_const(Cart, :LIMIT, 1) { }\nCart.send(:remove_const, :LIMIT)\nstub_const \"Cart::LIMIT\", 1" })
    ["stub_const(Object, :JbuilderTemplate, Cart) { }", "stub_const(Cart, name, 1)", "method(:const_set)", "def self.const_missing(name) = Cart", "eval \"const_set(:A, 1)\"", "x.send(:const_set, name, 1)"]
      .each { |text| assert_equal({}, built(HEAD, { "config/a.rb" => text }), text) }
    refute_empty built(HEAD, { "config/a.rb" => "JbuilderTemplate.include Helper\nJbuilderTemplate == x" })
  end

  # A constant that no text of the app gives.
  def test_a_constant_of_a_library_that_is_not_loaded
    task = "RuboCop::RakeTask.new(:rubocop)"
    assert_equal({ ["a.jbuilder", 1] => "singleton(::RuboCop::RakeTask)" }, built(task))
    ["module RuboCop\nend", "class Other::RakeTask\nend", "RakeTask = Cart", "RuboCop = Cart", "Object.const_set(:RuboCop, Cart)"].each { |text| assert_equal({}, built(task, { "a.rb" => text }), text) }
  end

  # The names that a text gives a value, which may be any class.
  def test_the_constants_that_hold_a_value
    values = ->(text) { Sigfactory::LibraryObjects.values({ "a.rb" => text })&.reject(&:empty?)&.sort }
    assert_equal ["Failure"], values.("class Cart\n  Failure = StandardError\nend")
    assert_equal ["Failure"], values.("Object.const_set(:Failure, StandardError)")
    ["for Failure in [IOError] do end", "(a, Failure), c = [1, IOError], 2", "Failure \\\n  = IOError", "eval(\"\\x46ailure = IOError\")"].each { |text| assert_equal ["Failure"], values.(text), text }
    assert_equal ["Failure"], values.("<% Failure = IOError %>"), "no Ruby"
    assert_empty values.("class Failure\nend\nputs(Failure)\nputs('Failure of a cart')")
    assert_nil values.("Object.const_set(name, StandardError)")
  end

  def test_a_class_that_a_struct_makes_there
    assert_equal({ ["a.jbuilder", 1] => "singleton(::Struct)" }, built("leaf = Struct.new(:terms).new(1)"))
    # The call starts on one line and names `new` on another.
    assert_equal({ ["a.jbuilder", 1] => "singleton(::Struct)", ["a.jbuilder", 3] => "singleton(::Struct)" }, built("leaf = Struct.new(:terms) do\n  def one = 1\nend.new([1])"))
    ["Class.new(Cart).new(1)", "Cart.new(1).new(2)", "x.new(1).new(2)"].each { |text| assert_equal({}, built(text, { "a.rb" => "class Cart\nend" }), text) }
    assert_equal({}, built("Struct.new(:a).new(1)", { "a.rb" => "def Struct.new(*) = Cart" }))
  end
end
