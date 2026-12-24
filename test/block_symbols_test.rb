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

  # `method`, `send`, and the like raise with no argument.
  def test_a_name_that_needs_an_argument_and_gets_none
    assert_equal 0, places("requests.map(&:define_method).uniq\nboxes.each(&:define_method)\nlist.sort_by(&:send)")
    { "two values" => "pairs.each_with_index.map(&:define_method)\npairs.each_with_object([], &:define_method)", "a def of the name" => "class Box\n  def define_method = self.class\nend\nboxes.map(&:define_method)",
      "a map of its own" => "class Rows\n  def map = yield(Box, :x)\nend\nrows.map(&:define_method)", "a call that runs with none" => "codes.map(&:eval)", "a method object" => "list.public_send(:map, &:define_method)" }.each { |why, text| assert_operator places(text), :>, 0, why }
  end

  def test_a_block_run_on_one_value_defines_nothing
    assert_equal 0, places("k.instance_eval(&name)\nk.instance_exec(1, &name)")
    assert_equal 1, places("k.instance_exec(1, 2, &name)")
  end

  NORM = "class A\n  def go(list) = list.each(&norm)\n  def norm\n    %s\n  end\nend\n"

  def test_a_method_whose_every_way_out_is_a_proc_gives_no_name
    { "a choice" => "case @style\n    when nil then ->(x) { x }\n    when 1 then :downcase.to_proc\n    else raise ArgumentError\n    end",
      "a rescue" => "proc { 1 }\n  rescue KeyError\n    nil\n  ensure\n    puts 1", "an early return" => "return :to_s if @a\n    ->(x) { x }" }.each { |why, body| assert_equal 0, places(format(NORM, body)), why }
    { "a symbol" => ":define_method", "a return in a block" => "[1].each { return pick }\n    nil", "a rescue" => "proc { 1 }\n  rescue KeyError\n    pick", "a break" => "[1].each { break pick }",
      "a yield" => "yield", "a parameter" => "@a" + "\n  end\n  def set(a) = @a = a\n  def run\n    A.new.set(pick)" }.each { |why, body| assert_equal 1, places(format(NORM, body)), why }
  end

  def test_a_method_that_something_else_may_answer_may_give_a_name
    text = format(NORM, "->(x) { x }")
    { "a second name" => "class B < A\n  alias norm pick\nend", "an accessor" => "class B < A\n  attr_reader :norm\nend", "a def below" => "class B < A\n  def norm = pick\nend", "a name spelled" => "B.define_method(:norm) { pick }" }.each { |why, more| assert_equal 1, places(text + more), why }
    assert_equal 1, places("class A < Top\n  def go(list) = list.each(&norm)\nend\nclass B\n  def norm = ->(x) { x }\nend"), "a def of another class"
    assert_equal 1, places("class A\n  def self.go(list) = list.each(&norm)\n  def norm = ->(x) { x }\nend"), "a def of the other side"
  end

  # A class below may give any symbol by a method that no text shows, so only
  # a block that takes one value is let go: its method gets no argument.
  def test_a_method_gives_no_name_where_the_block_takes_one_value
    text = format(NORM, "->(x) { x }")
    %w[map transform_keys group_by].each { assert_equal 0, places(text.sub("list.each", "list.#{_1}")), _1 }
    %w[select reject to_h lock].each { assert_equal 1, places(text.sub("list.each", "list.#{_1}")), _1 }
    { "an each of its own" => "class Rows\n  def each(&run) = run.call(Box, :x)\nend", "an each of two values" => "class Rows\n  def each = yield(Box, :x)\nend", "an each of any" => "class Rows\n  def each = yield(*row)\nend",
      "a yielder" => "Enumerator.new { |out| out.yield(Box, :x) }", "a pair of a memo" => "go(rows.each_with_object(:x))", "a hash's own" => "go(rows.select)", "another each" => "go(rows.each_header)", "a name" => "go(rows.to_enum(:each_header))" }.each { |why, more| assert_equal 1, places("#{text}#{more}"), why }
    { "one value" => "class Rows\n  def each = yield([Box, :x])\nend", "a def of two that is no each" => "def pair = yield(Box, :x)", "a block at once" => "rows.each.with_object({}) { |row, all| 1 }\nrows.select.with_index { |row, i| 1 }",
      "a constant's own" => "Paths.enum_for(path, 1)", "with its index" => "go(rows.each_with_index)" }.each { |why, more| assert_equal 0, places("#{text}#{more}"), why }
  end

  def test_the_probe_of_an_expectation_is_no_name
    probe = "it { expect { |b| lock.with(&b) }.%s }"
    ["to yield_control", "not_to yield_control", "to yield_control.exactly(2).times", "to(yield_with_args(1))"].each { assert_equal 0, places(format(probe, _1)), _1 }
    ["to custom", "to yield_control.and(custom)", "to(custom, yield_control)"].each { assert_equal 1, places(format(probe, _1)), _1 }
    assert_equal 1, places("it { expect { |b| list.each { |b| lock.with(&b) } }.to yield_control }")
    assert_equal 1, places("def yield_control = custom\n#{format(probe, "to yield_control")}")
  end

  def test_a_method_object_beside_a_method_named_method
    assert_equal 0, places("def method = option.to_s\ngo(&method(:run))")
    assert_equal 1, places("def method(name) = name\ngo(&method(:run))")
  end

  private

  def places(text)
    Sigfactory::BlockSymbols.new([["a.rb", Prism.parse(text).value]]) { %w[define_method eval].include?(_1) }.places.size
  end
end
