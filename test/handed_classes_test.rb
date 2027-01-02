# frozen_string_literal: true

require "test_helper"

# Which places of a text give a class of the app away as a value.
class HandedClassesTest < Minitest::Test
  def found(text) = Sigfactory::HandedClasses.new({ "a.rb" => text }).found

  def test_a_class_given_to_a_call_goes_on
    ["use Guard", "use(kind: Guard)", "use([Guard, 1])", "kind = Guard", "KINDS = { a: Guard }.freeze", "def kind = Guard", "Guard.then { use(_1) }", "use(\"Kit::Guard\")", "ok ? Guard : nil",
     "[Guard].each { use(_1) }", "[Guard].map { use(it) }", "[Guard].map { |one| one }", "[Guard].map(&use)", "use(&Guard)", "Guard.method(:new)", "[Guard].find { _1.name }", "raise Guard, 1", "Guard.exception(\"x\")"].each do |text|
      assert_equal({ "Guard" => "a.rb:1" }, found(text), text)
    end
  end

  def test_a_class_that_a_text_calls_or_asks_about_stays
    ["Guard.new(1)", "Kit::Guard.go", "class Big < Guard\nend", "x.is_a?(Guard)", "x.is_a?(Kit::Guard)", "case x\nwhen Guard then 1\nend", "begin\nrescue Guard\nend", "assert_equal Guard, x.class",
     "Guard === x", "x == Guard", "Guard::SIZE.size", "x in Guard", "[Guard].map { _1.new(1) }", "[Guard].map { it.new(1) }", "[Guard].any? { |one| one.fits?(x) }", "[Guard].include?(x)", "title(\"Guard\")"].each do |text|
      assert_empty found(text), text
    end
  end

  def test_self_is_the_class_in_its_body_and_its_class_methods
    ["use(self)", "def self.go = use(self)", "class << self\n  def go = use(self)\nend", "def go = use(self.class)", "def self.go\n  self\nend"].each do |body|
      assert_equal %w[Guard], found("class Guard\n#{body}\nend").keys, body
    end
    ["def go = use(self)", "def go = self.class.new", "def self.go = self.new(1)", "def self.go = new(1)", "def go = self.class == x.class"].each do |body|
      assert_empty found("class Guard\n#{body}\nend"), body
    end
  end

  def test_a_module_that_extends_a_class_gets_it
    assert_equal %w[Guard], found("Guard.extend(Kit::Maker)").keys
    assert_empty found("class Guard\n  extend Kit::Maker\nend")
  end

  def test_the_class_of_an_object_that_no_text_names_opens_every_one
    ["use(guard.class)", "use(guard.singleton_class.superclass)", "kind = guard.class", "use(\"a\#{guard}\", guard.class)", "module Kit\n  class Shop\n  end\nend\nuse(Kit::Shop.guard.class)"].each do |text|
      assert_match(/\Aa\.rb:\d\z/, Sigfactory::HandedClasses.new({ "a.rb" => text }).unnamed.to_s, text)
    end
    ["log(\"\#{error.class}: \#{error.message}\")", "guard.class.name", "guard.class == Guard", "guard.is_a?(other.class)", "use(Kit::Shop.guard.class)"].each do |text|
      assert_nil Sigfactory::HandedClasses.new({ "a.rb" => text }).unnamed, text
    end
  end

  def test_only_an_initialize_of_the_class_or_one_above_it_is_opened
    handed = Sigfactory::HandedClasses.new({ "a.rb" => "use Kit::Big" })
    method = Sigfactory::Parameters::Method.new(owner: "::Guard", name: "initialize", parameters: [], callers: ["::Guard", "singleton(::Guard)", "::Kit::Big"], open: nil, forwarders: [], above: [], unfollowed: {})
    assert_equal "a.rb:1 hands Kit::Big on, and what takes it may build one", handed.opening(method).open
    assert_nil handed.opening(method.with(name: "go")).open
    assert_nil handed.opening(method.with(callers: ["::Guard"])).open
    assert_equal "why", handed.opening(method.with(open: "why")).open
    any = Sigfactory::HandedClasses.new({ "a.rb" => "use(guard.class)" })
    assert_equal "a.rb:1 hands on the class of an object that the text does not name, and what takes it may build one", any.opening(method).open
  end
end
