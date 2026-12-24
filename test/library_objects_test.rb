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
    assert_equal({}, built("Cart.new(self)\nx.new(1)\nJbuilderTemplate.build(self)\nOther::JbuilderTemplate.new(1)"))
    assert_equal({}, built("[JbuilderTemplate.new(self), Cart.new(1)]"))
  end

  def test_a_text_that_may_change_the_name_or_the_class
    [
      "JbuilderTemplate = Cart", "JbuilderTemplate ||= Cart", "JbuilderTemplate, B = Cart, 1", "Object.const_set(name, Cart)", "Object.send(:remove_const, name)",
      "class JbuilderTemplate\n  def self.new(*) = Cart.new(1)\nend", "JbuilderTemplate.define_singleton_method(:new) { |*| Cart.new(1) }",
      "JbuilderTemplate.extend Making", "JbuilderTemplate.singleton_class.prepend Making",
      "class << JbuilderTemplate\n  def new(*) = Cart.new(1)\nend"
    ].each { |text| assert_equal({}, built(HEAD, { "config/a.rb" => text }), text) }
    refute_empty built(HEAD, { "config/a.rb" => "JbuilderTemplate.include Helper\nJbuilderTemplate == x" })
  end
end
