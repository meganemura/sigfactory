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
      "set_trace_func(handler)", "set_trace_func(proc { |*all| keep(all) })", "set_trace_func(proc { |event, file, line, id, frame, owner| keep(frame) })", "set_trace_func(proc { keep(_5) })",
      "set_trace_func(method(:trace).to_proc)", "def trace(event, file, line, id, frame, owner) = keep(frame)\nset_trace_func(method(:trace).to_proc)",
      "def trace(event, file, line, id, frame, owner) = super\nset_trace_func(method(:trace))"
    ].each { assert Uses.writer(_1), _1 }
    assert_equal 3, Uses.writer("def frame(&block)\n  # The caller's.\n  block.binding\nend\n")
  end

  def test_a_binding_of_a_block_is_told_from_one_of_any_frame
    assert_equal [nil, 2], Uses.places("def frame(&block)\n  @frames[block] ||= block.binding\nend\n")
    assert_equal 2, Uses.places("set_trace_func(handler) if block\nkeep(block.binding)\n".sub("set", "\nset")).first
    assert_equal [1, nil], Uses.places("blocks.map(&:binding)\n")
    assert_equal [nil, nil], Uses.places("keep(block)\n")
    assert Uses.traces?("TracePoint.new(:line) { keep(_1) }")
    assert Uses.traces?("RubyVM::DebugInspector.open { |frames| keep(frames.frame_binding(2)) }")
    assert Uses.traces?("keep(binding.of_caller(1))")
  end

  def test_a_read_and_a_binding_of_the_texts_own_are_quiet
    [
      "block.binding.local_variable_get(:size)", "block.binding.receiver", "block.binding.local_variables.size", "block.binding.eval(\"self\")", "eval(\"__FILE__\", block.binding)",
      "keep if block.binding", "binding", "template.result(binding)",
      # A compiler's own binding, which is no Binding.
      "compiler.binding.bound_variables", "socket.binding(1)",
      "set_trace_func(nil)", "set_trace_func(proc { |event, file, line| keep(line) })", "set_trace_func(->(event, file, line, id, frame, owner) { keep(line) })",
      "def trace(event, file, line, id, binding, owner)\n  set_trace_func nil\n  @file = file\nend\nset_trace_func method(:trace).to_proc",
      "def broken(", "# block.binding\n"
    ].each { assert_nil Uses.writer(_1), _1 }
  end

  def test_the_name_binding_handed_to_what_calls_it_counts
    [
      "block.send(:binding)", "block.public_send(\"binding\")", "block.method(:binding).call", "Proc.instance_method(:binding).bind_call(block)", "blocks.map(&:binding)",
      "alias_method :frame, :binding", "alias frame binding", "def_delegators :@block, :call, :binding", "def_delegator :@block, :binding, :frame", "delegate :binding, to: :block",
      "instance_delegate %i[call binding] => :@block", "delegate binding: :@block", "def_single_delegator :Block, :binding",
      "block.send(:public_send, :binding)", "block.__send__(\"send\", :try, :binding)", ":binding.to_proc.call(block)"
    ].each { assert Uses.writer(_1), _1 }
    # The word as data, and a method of the name that a text makes.
    [
      "words = %w[abort binding catch]", "class_option :binding, type: :string", "return unless name == :binding", "attr_reader :binding", "alias binding frame", "alias_method :binding, :frame",
      "def_delegators :binding, :bind", "def_delegator :@block, :frame, :binding", "block.send(:call, :binding)", "context.instance_eval('binding')", "builder.instance_eval { binding }"
    ].each { assert_nil Uses.writer(_1), _1 }
  end

  def test_a_bare_binding_in_a_method_that_a_text_puts_on_one_object_counts
    ["def block.frame = binding", "class << block\n  def frame = binding\nend", "block.define_singleton_method(:frame) { binding }",
     "def run(&block) = block.instance_eval { binding }", "def run(&block)\n  keep { block.instance_exec { self.binding } }\nend", "def run(&block) = block.instance_eval(\"binding\")", "def run(&block)\n  first = block\n  copy = first\n  copy.instance_eval { binding }\nend",
     "def run(&block)\n  block.extend(Frame)\n  binding\nend", "def run(&block)\n  FRAME.bind_call(block)\n  binding\nend"].each { assert Uses.writer(_1), _1 }
    # Whether a Proc answers the method of a class is asked of the method.
    ["def self.frame = binding", "class << self\n  def frame = binding\nend", "define_singleton_method(:frame) { binding }", "class Proc\n  def frame = binding\nend",
     "def run(box, &block) = box.instance_eval { binding }", "def run(&block)\n  block.instance_eval { size }\n  binding\nend"].each { assert_nil Uses.writer(_1), _1 }
  end

  def test_a_method_that_takes_the_binding_of_its_own_object_is_read_at_its_line
    text = "class Proc\n  def frame = binding\n  def size = 1\n  define_method(:kept) { self.binding }\n  class_eval \"def put = binding\"\nend\n"
    [2, 4, 5].each { assert Uses.own?(text, _1), _1 }
    refute Uses.own?(text, 3)
    assert Uses.own?("def size = 1; def frame = binding\n", 1)
    refute Uses.own?("class Object\n  attr_reader :size\nend\n", 2)
  end

  def test_a_string_of_code_that_runs_another_and_a_trace_of_a_thread_count
    [
      "block.binding.eval(\"Object.class_eval('size = nil')\")", "block.binding.eval(\"method(:eval)\")", "block.binding.eval(\"send(name, 1)\")",
      "Thread.current.add_trace_func(proc { |event, file, line, id, frame, owner| keep(frame) })", "def trace(...) = keep(...)\nset_trace_func(method(:trace).to_proc)",
      "refine Binding do\n  def put(name, value) = local_variable_set(name, value)\nend\nblock.binding.put(:size, nil)"
    ].each { assert Uses.writer(_1), _1 }
    assert_nil Uses.writer("block.binding.eval(\"send(:name)\")")
  end

  # Active Support's assertions run a string of the caller's own text.
  def test_the_assertions_file_is_read_where_its_strings_stand
    text = "def assert_difference(expression, &block)\n  before = eval(expression, block.binding)\nend\n"
    assert_equal 2, Uses.writer(text)
    assert_nil Uses.writer(text, asserts: true)
    assert_equal 1, Uses.writer("keep(block.binding)", asserts: true)
  end
end
