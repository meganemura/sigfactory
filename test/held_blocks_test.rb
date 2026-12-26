# frozen_string_literal: true

require "test_helper"

# What a local that is called may do to the object around it. Each form that
# writes the variable runs in Ruby too, by a call of a lambda that a local
# holds.
class HeldBlocksTest < Minitest::Test
  WRITES = {
    "a write in a lambda" => "-> { @x = nil }",
    "one of several" => "-> { @x, b = nil, 1 }",
    "an or" => "-> { @x &&= nil }",
    "a method that writes" => "-> { reset }",
    "one on self" => "-> { self.x = nil }",
    "a send" => "-> { send(:reset) }",
    "a computed send" => "-> { send(%w[reset].first) }",
    "a name" => "-> { instance_variable_set(:@x, nil) }",
    "a string of code" => "-> { eval(%w[reset].first) }",
    "a block in a block" => "-> { [1].each { @x = nil } }",
    "a method object" => "method(:reset)",
    "a computed method object" => "method(%w[reset].first)",
    "a block of a call" => "keep { @x = nil }"
  }.freeze
  KEEPS = ["-> { 1 }", "-> { @y = nil }", "-> { @x.to_s }", "method(:peek)", "-> { peek }", "-> { send(:peek) }"].freeze

  def test_what_a_held_block_may_write
    WRITES.each do |name, code|
      assert writes?(code), name
      assert_nil run_with(code), name
    end
    KEEPS.each do |code|
      refute writes?(code), code
      assert_equal 1, run_with(code), code
    end
  end

  # A call runs the block of a macro on the class, as it was written.
  def test_a_block_in_the_body_of_a_class
    refute blocks("class A\n  setup do\n    @x = nil\n  end\nend\n").write?(:@x) { true }
    assert blocks("class A\n  setup do\n    run { @x = nil }\n  end\nend\n").write?(:@x) { false }
    refute blocks("echo 'a' | {").write?(:@x) { true }
  end

  # A lambda, or an object that answers call, may hold the object under
  # another name than self.
  def test_an_object_that_other_code_holds
    clear = ->(name) { name == :reset }
    { "a call on another name" => "-> { desk.reset }", "a write of an attribute" => "-> { desk.reset += 1 }" }.each do |name, code|
      assert blocks("class Far\n  def go(desk) = keep(#{code})\nend\n").write?(:@x, &clear), name
    end
    assert blocks("class Clearer\n  def initialize(desk) = @desk = desk\n  def call = @desk.reset\nend\n").write?(:@x, &clear)
    refute blocks("class Clearer\n  def run = @desk.reset\nend\n").write?(:@x, &clear)
    # The way from call to the write may go through other defs.
    ["def run = @desk.reset", "def run = go\n  def go = @desk.send(:reset)", "def run = other.go\nend\nclass Other\n  def go = desk.reset += 1", "def run = @desk.public_send(name)", "def run = @desk.instance_eval(code)"].each do |line|
      assert blocks("class Clearer\n  def call = run\n  #{line}\nend\n").write?(:@x, &clear), line
    end
    ["def run = @desk.other", "def run = instance_variable_set(:@y, 1)", "def run = 1\n  def go = @desk.reset"].each do |line|
      refute blocks("class Clearer\n  def call = run\n  #{line}\nend\n").write?(:@x, &clear), line
    end
  end

  def test_a_class_that_hands_its_self_on
    desk = ->(line) { blocks("class Desk\n  def after\n    #{line}\n  end\nend\n") }
    ["hook = Clearer.new(self)", "desk = self", "[self]", "self", "tap { |me| keep(me) }", "self.then { |me| keep(me) }"].each do |line|
      assert desk.(line).write?(:@x, classes: %w[Desk]) { false }, line
      refute desk.(line).write?(:@x, classes: %w[Chair]) { false }, line
    end
    ["self.size", "self[1]", "self.size ||= 1", "def self.run = 1", "other.tap { 1 }", "class << self; end"].each { |line| refute desk.(line).write?(:@x, classes: %w[Desk]) { false }, line }
    refute blocks("class Desk\n  register self\nend\n").write?(:@x, classes: %w[Desk]) { false }
    assert blocks("module Told\n  def tell = keep(self)\nend\n").write?(:@x, classes: %w[Desk]) { false }
  end

  private

  def blocks(*texts) = Sigfactory::HeldBlocks.new(texts)

  def held(code)
    "class Held\n  attr_accessor :x\n\n  def reset = @x = nil\n\n  def peek = @x\n\n  def keep(&block) = block\n\n  def run\n    @x = 1\n    held = #{code}\n    held.call\n    @x\n  end\nend\n"
  end

  def writes?(code) = blocks(held(code)).write?(:@x) { %i[reset x=].include?(_1) }

  def run_with(code) = Module.new.tap { |around| around.module_eval(held(code)) }.const_get(:Held).new.run
end
