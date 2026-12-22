# frozen_string_literal: true

require "test_helper"

# A library that takes the Binding of its caller's block can write the
# caller's locals. Only a place whose text shows a read alone is quiet.
class BindingUsesTest < Minitest::Test
  Uses = Sigfactory::BindingUses

  def test_a_place_that_may_write_a_local_of_the_callers_frame_counts
    [
      "block.binding.local_variable_set(:size, nil)", "block.binding", "keep(block.binding)", "frame = block.binding", "block&.binding&.irb",
      "block.binding.eval(code)", "block.binding.eval(\"size = 1\")", "eval(code, block.binding)", "block.binding.send(name, :size)", "block.binding.tap { keep(_1) }",
      "class Proc\n  def frame = binding\nend", "class ::Proc\n  def frame = self.binding\nend",
      "set_trace_func(handler)", "set_trace_func(proc { |*all| keep(all) })", "set_trace_func(proc { |event, file, line, id, frame, owner| keep(frame) })", "set_trace_func(proc { keep(_5) })",
      "set_trace_func(method(:trace).to_proc)", "def trace(event, file, line, id, frame, owner) = keep(frame)\nset_trace_func(method(:trace).to_proc)",
      "def trace(event, file, line, id, frame, owner) = super\nset_trace_func(method(:trace))"
    ].each { assert Uses.writer(_1), _1 }
    assert_equal 3, Uses.writer("def frame(&block)\n  # The caller's.\n  block.binding\nend\n")
  end

  def test_a_read_and_a_binding_of_the_texts_own_are_quiet
    [
      "block.binding.local_variable_get(:size)", "block.binding.receiver", "block.binding.local_variables.size", "block.binding.eval(\"self\")", "eval(\"__FILE__\", block.binding)",
      "keep if block.binding", "binding", "template.result(binding)", "class Proc\n  class Kept\n    def frame = binding\n  end\nend",
      # A compiler's own binding, which is no Binding.
      "compiler.binding.bound_variables", "socket.binding(1)",
      "set_trace_func(nil)", "set_trace_func(proc { |event, file, line| keep(line) })", "set_trace_func(->(event, file, line, id, frame, owner) { keep(line) })",
      "def trace(event, file, line, id, binding, owner)\n  set_trace_func nil\n  @file = file\nend\nset_trace_func method(:trace).to_proc",
      "def broken(", "# block.binding\n"
    ].each { assert_nil Uses.writer(_1), _1 }
  end

  # Active Support's assertions run a string of the caller's own text.
  def test_the_assertions_file_is_read_where_its_strings_stand
    text = "def assert_difference(expression, &block)\n  before = eval(expression, block.binding)\nend\n"
    assert_equal 2, Uses.writer(text)
    assert_nil Uses.writer(text, asserts: true)
    assert_equal 1, Uses.writer("keep(block.binding)", asserts: true)
  end
end
