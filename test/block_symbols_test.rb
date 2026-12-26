# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/block_symbols"

class BlockSymbolsTest < Minitest::Test
  def test_a_value_the_text_does_not_show_may_be_a_name
    assert_equal 1, places("go(&name)")
    assert_equal 1, places("go(&%w[define_ method].join.to_sym)")
    assert_equal 1, places("[:a].each { |n| go(&n) }")
    assert_equal 1, places("name.to_proc.call(1)")
    assert_equal 1, places("name.then(&:to_proc)")
  end

  def test_a_proc_a_method_object_and_another_name_are_none
    assert_equal 0, places("go(&nil)\ngo(&proc { 1 })\ngo(&->(x) { x })\ngo(&Proc.new { 1 })\ngo(&method(:puts))\ngo(&:to_s)")
    assert_equal 0, places("def a(&run)\n  run ||= proc { 1 }\n  go(&run)\nend")
    assert_equal 0, places("def a(&) = go(&)")
  end

  def test_a_parameter_is_what_its_calls_pass
    body = "def a(x, by = nil) = go(&by)\n"

    assert_equal 0, places("#{body}a(1)\na(1, :to_s)")
    assert_equal 1, places("#{body}a(1, :define_method)")
    assert_equal 1, places("#{body}a(*list)")
    assert_equal 1, places("#{body}method(:a).call(1, 2)")
    assert_equal 1, places("def a(by:) = go(&by)\na(by: :define_method)")
    assert_equal 1, places("def a(by:) = go(&by)\na(**options)")
  end

  def test_an_instance_variable_is_what_its_writes_give
    body = "def initialize(&run) = @run = run\ndef a = go(&@run)\n"

    assert_equal 0, places(body)
    assert_equal 1, places("#{body}def b = @run = :define_method")
    assert_equal 1, places("#{body}instance_variable_set(name, 1)")
    assert_equal 0, places("#{body}attr_accessor :run\nk.run = nil")
    assert_equal 1, places("#{body}attr_accessor :run\nk.run = name")
    assert_equal 1, places("#{body}attr_accessor :run\nk.run, b = pair")
    assert_equal 1, places("#{body}attr_accessor(*names)\nk.run = name")
    assert_equal 1, places("#{body}attr_accessor :run\nk.public_send(\"\#{a}=\", 1)")
    assert_equal 0, places("#{body}attr_accessor :run\nk.public_send(\"set_\#{a}\", 1)")
  end

  def test_a_block_run_on_one_value_defines_nothing
    assert_equal 0, places("k.instance_eval(&name)\nk.instance_exec(1, &name)")
    assert_equal 1, places("k.instance_exec(1, 2, &name)")
  end

  private

  def places(text)
    Sigfactory::BlockSymbols.new([["a.rb", Prism.parse(text).value]]) { _1 == "define_method" }.places.size
  end
end
