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

  private

  def blocks(*texts) = Sigfactory::HeldBlocks.new(texts)

  def held(code)
    "class Held\n  attr_accessor :x\n\n  def reset = @x = nil\n\n  def peek = @x\n\n  def keep(&block) = block\n\n  def run\n    @x = 1\n    held = #{code}\n    held.call\n    @x\n  end\nend\n"
  end

  def writes?(code) = blocks(held(code)).write?(:@x) { %i[reset x=].include?(_1) }

  def run_with(code) = Module.new.tap { |around| around.module_eval(held(code)) }.const_get(:Held).new.run
end
