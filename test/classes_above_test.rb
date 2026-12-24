# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/classes_above"
require "sigfactory/names/given_names"
require "sigfactory/library_calls"
require "sigfactory/reflect"

# Which classes of the libraries stand above a class of the app, so which
# calls there on their own self can come to its private methods.
class ClassesAboveTest < Minitest::Test
  KIT = "module Kit\n  class Base; end\n  class TestCase < Base\n  end\nend\n"
  VISITOR = "class Visitor\n  TABLE = Kinds.new\n  def visit(node, seed) = send(TABLE[node], node, seed)\nend\n"

  def above(name, *texts, loaded: {}) = Sigfactory::ClassesAbove.new(texts, loaded).of([name], ["ShelfTest"])&.sort

  def test_the_classes_that_the_texts_write
    assert_equal %w[Base BasicObject Kit::Base Kit::TestCase Object ShelfTest TestCase], above("Kit::TestCase", KIT)
    # A class of the same last name in another module is no other one.
    assert_equal above("Kit::TestCase", KIT), above("Kit::TestCase", KIT, "class Unit::TestCase < ::Unit::Other; end\nclass Unit::Other; end\n")
    assert_includes above("TestCase", KIT, "class Unit::TestCase < ::Unit::Other; end\nclass Unit::Other; end\n"), "Unit::Other"
    assert_equal %w[BasicObject Kit::Base Kit::TestCase Object ShelfTest], above("Kit::TestCase", "", loaded: { "Kit::TestCase" => %w[Kit::Base Object BasicObject], "Rows" => ["Row"] })
  end

  def test_a_name_that_may_hold_any_class
    [[], ["class Kit::TestCase < Struct.new(:a); end"], [KIT, "class Kit::TestCase < pick(Base); end"], [KIT, "TestCase = Visitor"], [KIT, "Kit::TestCase ||= Visitor"], [KIT, "Kit::Base, B = Visitor, 1"], [KIT, "Kit = Other"],
     [KIT, "Kit.const_set(:TestCase, Visitor)"], ["class Kit::TestCase < Hidden; end"]].each { |texts| assert_nil above("Kit::TestCase", *texts), texts.last }
    [[KIT, "a = TestCase == Base"], [KIT, "{ TestCase => 1 }"], [KIT, "shelf.TestCase = 1"], [KIT, "LoudTestCase = 1"], [KIT, "# TestCase = Visitor"]].each { |texts| refute_nil above("Kit::TestCase", *texts), texts.last }
  end

  def test_the_classes_that_the_apps_texts_write
    shelf = "class ShelfTest < BaseTest\n  private\n  def refused(side, row) = Rows.public_send(side, row)\nend\n"
    asked = ->(*texts) { Sigfactory::GivenNames.asked(texts) }
    assert_equal ["BaseTest<Kit::TestCase?<ShelfTest#refused"], asked.(shelf, "class BaseTest < Kit::TestCase; end\n")
    assert_equal ["BaseTest?<ShelfTest#refused"], asked.(shelf)
    assert_equal ["::Object<ShelfTest#refused"], asked.(shelf.sub(" < BaseTest", ""))
    # Any class may stand above these.
    ["class BaseTest < Struct.new(:a); end", "BaseTest = Class.new(Kit::TestCase)", "eval \"class BaseTest < Visitor; end\"", "BaseTest = Kit::TestCase", "module ShelfTest; end", "Object.const_set(name, Visitor)", "BaseTest = pick"].each { assert_equal ["ShelfTest#refused"], asked.(shelf, "#{_1}\n"), _1 }
    assert_equal ["ShelfTest#refused"], asked.(shelf.sub("class ShelfTest < BaseTest", "module ShelfTest"))
  end

  # A class of a library reaches a private method of the app where it stands
  # above the app's class, and where it stands below it.
  def test_the_classes_that_are_related
    related = ->(text, line = ["Kit::TestCase?", "ShelfTest"]) { Sigfactory::ClassesAbove.new([KIT, text], {}).related([line]) }
    assert_nil related.("", ["ShelfTest"])
    held = related.("class Visitor; end\nclass Low < ShelfTest; end\nclass Lower < Low; end\nclass Open < pick(Base); end\nWalker = Kit::TestCase\nclass Walker; end\n")
    assert_equal({ "Visitor" => false, "TestCase" => true, "Base" => true, "Low" => true, "Lower" => true, "Open" => true, "Walker" => true, "Unseen" => true, "Object" => true },
      %w[Visitor TestCase Base Low Lower Open Walker Unseen Object].to_h { [_1, held.include?(_1)] })
    # Each class is an object of Class.
    assert_includes related.("class Visitor; end", ["::Object", "Class"]), "Visitor"
  end

  def test_a_call_of_a_class_on_its_own_self
    passed = ->(text, above) { Sigfactory::LibraryCalls.in(text, { "refused" => ["#"] }, Set["Object"], Sigfactory::LibraryCalls::SENDS, Sigfactory::LibraryValues.none(["refused"]), [//], {}, Set.new, { "refused" => above&.to_set }).fetch("refused", []) }
    assert_empty passed.(VISITOR, %w[ShelfTest TestCase Object])
    assert_equal [[nil, nil]], passed.(VISITOR, %w[ShelfTest Visitor Object])
    assert_equal [[nil, nil]], passed.(VISITOR, nil)
    # Such an object may be the self of a module's method and of a block, and
    # a receiver may hold one.
    ["module Visitor\n  def visit(node, seed) = send(TABLE[node], node, seed)\nend", "class Visitor\n  def visit(node, seed) = node.each { send(TABLE[node], node, seed) }\nend",
     "class Visitor\n  def visit(node, seed) = node.send(TABLE[node], node, seed)\nend", "class Visitor\n  def node.visit(seed) = send(TABLE[1], node, seed)\nend", "class Visitor; end\ndef visit(node, seed) = send(TABLE[node], node, seed)",
     "class << node\n  def visit(seed) = send(TABLE[1], node, seed)\nend"].each { assert_equal [[nil, nil]], passed.(_1, %w[ShelfTest Object]), _1 }
    assert_empty passed.("class Visitor\n  def visit(node, seed) = refused(node, seed)\nend", %w[ShelfTest Object])
  end

  def test_what_reflect_reads_of_the_libraries
    Dir.mktmpdir do |dir|
      kit, visitor = [["kit.rb", KIT], ["visitor.rb", VISITOR]].map { |name, text| File.join(dir, name).tap { |path| File.write(path, text) } }
      asked = "Kit::TestCase?<ShelfTest#refused"
      assert_equal({ asked => [] }, Sigfactory::Reflect.library_calls([asked], [kit, visitor]))
      assert_equal({ "ShelfTest#refused" => [[nil, nil]] }, Sigfactory::Reflect.library_calls(["ShelfTest#refused"], [kit, visitor]))
      # The objects of another class with a method of the name count too.
      assert_equal [[nil, nil]], Sigfactory::Reflect.library_calls([asked, "RackTest#refused"], [kit, visitor]).fetch(asked)
      File.write(kit, KIT.sub("class Base", "class Base < Visitor"))
      assert_equal({ asked => [[nil, nil]] }, Sigfactory::Reflect.library_calls([asked], [kit, visitor]))
    end
  end

  # The answers of the last read stand while the texts, the asked methods, and
  # the classes of the process that they were made from are the same.
  def test_what_reflect_keeps_of_the_libraries
    Dir.mktmpdir do |dir|
      kit, visitor = [["kit.rb", KIT], ["visitor.rb", VISITOR]].map { |name, text| File.join(dir, name).tap { |path| File.write(path, text) } }
      line, one, either = %w[Kit::TestCase?<ShelfTest#refused ShelfTest#refused ShelfTest*refused]
      path = File.join(dir, "cache/libraries.json")
      reads = 0
      calls = lambda do |*asked, loaded: {}|
        reads = 0
        holding(loaded, -> { reads += 1 }) { Sigfactory::Reflect.library_calls(asked, [kit, visitor], Sigfactory::LibraryCache.new(path)) }
      end
      asked = [line, either]
      first = { line => [], either => [[nil, nil]] }
      assert_equal [first, 2], [calls.(*asked), reads]
      assert_equal [first, 0], [calls.(*asked), reads]
      # A class that no asked one may be changes nothing, and one that puts
      # the caller's class above the asked one does.
      assert_equal [first, 0], [calls.(*asked, loaded: { "Other" => %w[Object] }), reads]
      above = { "Kit::TestCase" => %w[Visitor Object BasicObject] }
      assert_equal [{ line => [[nil, nil]], either => [[nil, nil]] }, 1], [calls.(*asked, loaded: above), reads]
      assert_equal [first, 1], [calls.(*asked), reads]
      assert_equal [{ one => [[nil, nil]] }, 1], [calls.(one), reads]
      calls.(*asked)
      File.write(visitor, "")
      assert_equal [{ line => [], either => [] }, 2], [calls.(*asked), reads]
    end
  end

  # Several processes read a long list of files, and what any of them asked
  # about the classes of the process stands beside the answers, or the next
  # boot would take them for good though such a class came to stand above.
  def test_what_every_process_looked_up_is_kept
    Dir.mktmpdir do |dir|
      names = Array.new(Sigfactory::SideBySide::SHORT) { "Visitor#{_1}" }
      files = { "Kit" => KIT, **names.to_h { [_1, VISITOR.sub("Visitor", _1)] } }.map { |name, text| File.join(dir, "#{name}.rb").tap { |path| File.write(path, text) } }
      path = File.join(dir, "cache/libraries.json")
      asked = "Kit::TestCase?<ShelfTest#refused"
      assert_equal({ asked => [] }, Sigfactory::Reflect.library_calls([asked], files, Sigfactory::LibraryCache.new(path)))
      looked_up, = JSON.parse(File.read(path)).fetch("library_calls").fetch("value")
      assert_empty names - looked_up.keys
    end
  end

  private

  # Runs the block with these classes in the process, and says when the texts
  # are read.
  def holding(loaded, read)
    reflect = Sigfactory::Reflect
    held, among = %i[superclasses calls_among].map { reflect.method(_1) }
    reflect.define_singleton_method(:superclasses) { loaded }
    reflect.define_singleton_method(:calls_among) do |*given|
      read.call
      among.call(*given)
    end
    yield
  ensure
    reflect.define_singleton_method(:superclasses, held) if held
    reflect.define_singleton_method(:calls_among, among) if among
  end
end
