# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/names/foreign_classes"

# Which calls of new are made on a constant that gives no class of the app.
class ForeignClassesTest < Minitest::Test
  TASK = "task :play do\n  Printer::Runner.new(\"a\", \"b\").print\nend\n"

  def calls(other = "", text: TASK, names: []) = Sigfactory::ForeignClasses.new([text, "class Order\nend\n", other], names).calls(text)

  def test_a_constant_that_the_app_does_not_have
    assert_equal({ 2 => "Printer::Runner" }, calls)
    assert_equal({ 1 => "::Runner", 2 => "::Runner" }, calls(text: "::Runner\n  .new(1)\n"))
    assert_equal({ 2 => "Printer::Runner" }, calls("Runners = Order\nRUNNER = \"Runner of all\"\nSAID = \"the class \#{name} of a Runner\"\nclass Runners\nend\n"))
    assert_equal({ 2 => "Printer::Runner" }, calls(names: ["Order", "Printer"]))
  end

  def test_a_name_that_the_app_gives_a_class
    [
      "class Runner\nend", "module Shop\nclass Runner < Order\nend\nend", "module Runner\nend", "Runner = Order", "Shop::Runner = Order", "Shop::Runner ||= Order", "Runner = Class.new(Order)",
      "Shop.const_set(:Runner, Order)", "Shop.const_set(name, Order)", "Shop.send(:const_set, :Runner, Order)", "Object.class_eval(\"Runner = Order\")", "stub_const(\"Printer::Runner\", Order)", "stub_const(name, Order)",
      "autoload :Runner, \"shop/runner\"", "deprecate_constant \"Runner\", \"::Order\", deprecator: old", "deprecate_constant(name, \"::Order\", deprecator: old)", "keep :Runner, Order", "NAMES = %w[Printer::Runner]", "keep \"\#{top}::Runner\", Order", "def Object.const_missing(name) = Order", "Object.define_singleton_method(:const_missing) { |_| Order }",
      "class Order < Printer::Runner\nend", "Late = Class.new(Printer::Runner)", "Runner, Other = Order, nil",
      "eval(\"class Runner < Order; end\")", "eval(\"class Printer::Runner < Order; end\")", "eval(\"Runner = Order\")", "eval(\"Runner ||= Order\")", "eval(\"Runner, Other = Order, nil\")", "eval <<~CODE\n  module Runner\n  end\nCODE",
      "eval(\"class \#{name} < Order; end\")", "eval(\"class Run\#{rest} < Order; end\")"
    ].each { |other| assert_empty calls(other), other }
    assert_empty calls(names: ["Shop::Runner"])
  end

  def test_what_is_no_constant_alone
    ["runner.new(1)", "klass::Runner.new(1)", "Printer.runner.new(1)", "self.class.new(1)", "new(1)", "Runner.new(Order.new(1))", "Runner.build(1)"].each { |text| assert_empty calls(text:), text }
    assert_equal({ 1 => "Runner" }, calls(text: "Runner.new(1)\nOrder.new(1)\n"))
  end
end
