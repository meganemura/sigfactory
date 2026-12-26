# frozen_string_literal: true

require "test_helper"
require "sigfactory/other_bodies"

# OtherBodies names the defs that a method of another body may answer for,
# where the text that brings the two together does not name the class.
class OtherBodiesTest < Minitest::Test
  BASE = "class Q\n  def way = 1\n  def self.way = 1\n  def other = 1\nend\nmodule M\n  def way = 2\nend\n"

  def lines(text, mixed: Set.new)
    texts = { "a.rb" => text }
    Sigfactory::OtherBodies.reasons(texts, Sigfactory::Redefined.definitions(texts), mixed).keys.map(&:last)
  end

  def test_a_module_that_code_mixes_in_while_it_runs
    assert_equal [2, 3, 7], lines(BASE, mixed: Set["M"])
    assert_equal [2, 3, 7], lines(BASE, mixed: nil)
    assert_empty lines(BASE, mixed: Set["Other"])
    assert_empty lines("module M\n  def self.way = 1\nend\nclass Q\n  def way = 1\nend\n", mixed: Set["M"])
    why = Sigfactory::OtherBodies.reasons({ "a.rb" => BASE }, Sigfactory::Redefined.definitions({ "a.rb" => BASE }), Set["M"])
    assert_equal "def at a.rb:7, in a module that code mixes in while it runs, may answer for it", why.fetch(["a.rb", 2])
    assert_equal "def at a.rb:2, in a class that may take this module while the code runs, may answer for it", why.fetch(["a.rb", 7])
  end

  def test_a_class_opened_again_under_another_name
    own = "class Q\n  def way = 1\nend\nclass Two\n  def way = 1\nend\n"
    body = "class Other\n  def way = 2\nend\n"
    ["Other = Q", "Other ||= Q", "P::Other = Q", "Object.const_set(:Other, Q)", "Object.send(:const_set, \"Other\", Q)", "Object.const_set([\"Oth\", \"er\"].join, Q)"].each { |line| assert_equal [2], lines("#{own}#{line}\n#{body}"), line }
    ["Other = made", "Other, One = Q, 2", "Other = Q.freeze", "kind = Q\nOther = kind", "Object.const_set(name, kind())"].each { |line| assert_equal [2, 5], lines("#{own}#{line}\n#{body}") - [own.lines.size + line.lines.size + 2], line }
    ["", "Other = Class.new(Q)", "Other = Struct.new(:a)", "Third = Q", "Other = 1", "Object.const_set(name, Class.new(Q))"].each { |line| assert_empty lines("#{own}#{line}\n#{body}"), line }
    assert_equal [2, 5], lines("#{own}Other = Q\nclass Other\n  class Inner\n    def way = 2\n  end\nend\n")
  end
  def test_a_module_put_only_into_classes_the_text_names_is_left_to_redefined
    placed = "#{BASE}Q.prepend(M)\nclass Z\n  include M\nend\n"

    assert_empty lines(placed, mixed: Set["M"])
    assert_equal [2, 3, 7], lines("#{placed}def go(kind) = kind.include(M)\n", mixed: Set["M"])
    assert_equal [2, 3, 7], lines("#{placed}Y = Q\nY.include(M)\n", mixed: Set["M"])
    assert_equal [2, 3, 7], lines("#{placed}[M].each { Q.include(_1) }\n", mixed: Set["M"])
  end
  # The include of a script goes into Object, behind the class, but may stand
  # ahead of another module and of a method of Object's. The class answers for
  # the module's own def.
  def test_a_module_that_a_text_finds_by_a_name
    text = "module Loud\n  def loud = 1\nend\nclass Cup\n  include Loud\nend\nclass Box\n  def loud = 'w'\nend\n"
    kept = ->(more, mixed) { Sigfactory::OtherBodies.reasons({ "a.rb" => text + more }, Sigfactory::Redefined.definitions({ "a.rb" => text + more }), mixed).key?(["a.rb", 2]) }
    refute kept.("", nil)
    assert kept.("NAME = \"Loud\"\n", nil)
    assert kept.("NAMES = %i[Loud]\n", nil)
    assert kept.("def got(name) = Object.const_get(name)\n", nil)
    assert kept.("Cup.ancestors\n", nil)
    refute kept.("Cup.ancestors\n", Set.new)
  end

  def test_a_module_that_the_top_of_a_text_mixes_in
    loud = "module Loud\n  def go = 1\nend\ninclude Loud\n"
    assert_equal [2], lines("#{loud}class Crate\n  def go = 2\nend\n", mixed: Set["Loud"])
    ["module Crate\n  def go = 2\nend\n", "class Object\n  def go = 2\nend\n", "class Crate\n  def go = 2\nend\nlate.include(Loud)\n", "class Crate\n  def go = 2\nend\nlate.class_eval(File.read(path))\n"].each { assert_equal [6], lines("#{loud}#{_1}", mixed: Set["Loud"]) - [2], _1 }
  end

  # A test may open a class to mix the module in, which the booted app does
  # not show.
  def test_what_goes_into_object_alone
    loud = "module Loud\n  def go = 1\nend\n"
    alone = ->(text) { Sigfactory::OtherBodies.behind({ "a.rb" => "#{loud}#{text}" }, alone: true) }

    assert_equal Set["Loud"], alone.("include Loud\n")
    ["class Crate\n  include Loud\nend\n", "class Crate\nend\nCrate.include(Loud)\n", "include Loud\nclass Crate\n  include Loud\nend\n"].each { |text| assert_empty alone.(text), text }
    assert_equal Set["Loud"], Sigfactory::OtherBodies.behind({ "a.rb" => "#{loud}class Crate\n  include Loud\nend\n" })
  end

  def test_a_module_takes_its_own_modules_and_class_methods_along
    assert_equal [2, 3, 7], lines("#{BASE}module Outer\n  include M\nend\n", mixed: Set["Outer"])
    assert_equal [2, 3, 7], lines("#{BASE}module Outer\nend\nOuter.include(M)\n", mixed: Set["Outer"])
    assert_equal [2, 3, 7], lines("class Q\n  def way = 1\n  def self.way = 1\nend\nmodule Outer\n  module ClassMethods\n    def way = 2\n  end\nend\n", mixed: Set["Outer"])
  end
end
