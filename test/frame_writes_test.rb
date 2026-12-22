# frozen_string_literal: true

require "test_helper"
require "sigfactory/frame_writes"

# Which texts of an app may write a local by its name, and which defs then
# hold a local that the checkers type from its writes alone.
class FrameWritesTest < Minitest::Test
  ONE = "def a\n  x = 1\n  take(x)\n  x\nend\n"

  def anywhere(text, unread = []) = Sigfactory::FrameWrites.anywhere({ "app/models/a.rb" => text }, unread)

  def scan(text, place = nil) = Sigfactory::FrameWrites.scan(text, place)

  def test_a_name_that_leads_to_a_binding_counts_wherever_it_stands
    [
      "blk.binding.local_variable_set(:x, 1)", "blk.binding", "blk&.binding", "binding", "Kernel.binding", "fill(binding)", "blk.send(:binding)",
      "blk.public_send('binding')", "%i[binding].each { blk.send(_1) }", "frames.map(&:binding)", "alias frame binding", "blk.method(:binding)",
      "{ binding: 1 }.each_key { blk.send(_1) }", "frame.local_variable_set(:x, 1)", "frame.send(:local_variable_set, :x, 1)",
      "set_trace_func(tracer)", "ObjectSpace.each_object(Binding) { fill(_1) }", "blk.instance_eval('binding')",
      "run('blk.binding.eval(code)')", "run(\"\#{name}.binding\")", "method(:eval)", "binding.eval(code)"
    ].each { |text| assert_equal "app/models/a.rb:1", anywhere(text), text }
  end

  def test_a_text_that_names_none_does_not_count
    [
      "x = 1", "yield", "blk.call", "raise 'no key binding'", "test('stops DNS rebinding') { }", "execute(sql, bindings)", "book.bind(1)",
      "# blk.binding.local_variable_set(:x, 1)"
    ].each { |text| assert_nil anywhere(text), text }
  end

  def test_a_binding_that_is_only_read_where_it_is_made_does_not_count
    assert_nil anywhere("binding.local_variable_get(:class)")
    assert_nil anywhere("blk.binding.receiver")
    assert_nil anywhere("blk.binding.source_location")
    assert_equal "app/models/a.rb:1", anywhere("frame = binding; frame.local_variable_get(:x)")
  end

  # Active Support runs the string in the frame of the assertion's block.
  def test_a_string_handed_to_an_assertion_counts_where_it_may_write
    assert_equal "app/models/a.rb:1", anywhere("assert_difference('x = Box.count') { x }")
    assert_equal "app/models/a.rb:1", anywhere("assert_changes(code) { x }")
    assert_equal "app/models/a.rb:1", anywhere("assert_difference(['Box.count', 'x += 1']) { x }")
    ["assert_difference('Box.count', 1) { x }", "assert_no_changes(-> { x }) { x }", "assert_difference({ 'Box.count' => 1 }) { x }"].each { |text| assert_nil anywhere(text), text }
  end

  # The assertion's block is written out, so the string runs in a frame of
  # this text and no other text loses a type.
  def test_a_string_with_a_value_in_it_counts_in_the_text_of_its_assertion_alone
    ["assert_difference(\"Box.find(\#{box.id}).count\", 1) { x }", "assert_changes([\"\#{name}.count\", 'Box.count']) { x }", "assert_no_difference({ \"\#{name}.count\" => 1 }) { x }"].each do |call|
      assert_nil anywhere(call), call
      found = Sigfactory::FrameWrites.scan("class BoxTest\n  def one = 1\n  def two(x) = take(x)\n  test(\"it\") do\n    x = 1\n    #{call}\n    take(x)\n  end\nend\n", nil)
      assert_equal [3], found.defs.keys, call
      assert_equal [3, 4, 6, 7], found.lines.to_a.sort, call
    end
    ["assert_difference(\"\#{name}.count\", &blk)", "assert_difference(\"\#{name}.binding\") { x }", "assert_difference(\"\#{blk.binding}\") { x }",
     "assert_difference([\"\#{name}.count\", code]) { x }", "assert_difference({ **codes, \"\#{name}.count\" => 1 }) { x }"].each { |call| assert_equal "app/models/a.rb:1", anywhere(call), call }
  end

  def test_two_names_the_text_does_not_spell_can_give_a_binding_and_write_through_it
    assert_nil anywhere("blk.public_send(name)")
    assert_nil anywhere("frame.public_send(name, :x, 1)")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:2", anywhere("frame = blk.public_send(name)\nframe.public_send(other, :x, 1)\n")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:1", anywhere("blk.method(name)")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:1", anywhere("blk.public_send(*names).public_send(name)")
  end

  def test_a_computed_name_with_a_text_that_no_such_name_has_does_not_count
    assert_nil anywhere("a.send(\"old_\#{key}\")\na.send(\"\#{key}=\", 1)\n")
    refute_nil anywhere("a.send(\"\#{key}ing\")\na.send(\"local_\#{key}\", :x, 1)\n")
  end

  def test_a_text_that_prism_refuses_is_searched_for_the_names
    assert_equal "app/models/a.rb", anywhere("%p= fill(blk.binding)\n- if\n")
    assert_nil anywhere("#!/bin/sh\neval \"$(tool env)\" )\n")
    assert_equal "a template with no Ruby read of it", anywhere("x = 1", ["%p= fill(blk.binding)"])
    assert_nil anywhere("x = 1", ["%p Two sheets in one binding"])
  end

  def test_a_place_marks_every_def_that_reads_a_local_and_the_carriers_around_the_reads
    found = scan("#{ONE}def b = 1\ndef c\n  x = 1\n  nil\nend\n", "app/models/b.rb:3")
    assert_equal({ 1 => "a local of the method at line 1 may be written by its name (app/models/b.rb:3), which the checker does not see" }, found.defs)
    assert_equal [3], found.lines.to_a
  end

  def test_with_no_place_no_def_is_marked
    assert_empty scan(ONE).defs
  end

  def test_a_parameter_a_bare_super_and_an_operator_write_read_a_local
    place = "app/models/b.rb:3"
    assert_equal [1, 2, 6], scan("def a(x) = x\ndef b(x)\n  super\nend\n\ndef c(x)\n  @y = (x ||= 1)\nend\n", place).defs.keys.sort
    assert_equal [3, 7], scan("def a(x) = x\ndef b(x)\n  super\nend\n\ndef c(x)\n  @y = (x ||= 1)\nend\n", place).lines.sort
  end

  def test_a_def_in_a_def_has_a_frame_of_its_own
    assert_equal [2], scan("def a\n  def b(x) = x\n  1\nend\n", "app/models/b.rb:3").defs.keys
  end

  def test_a_string_that_runs_in_a_def_marks_that_def_alone
    %w[eval instance_eval self.class.class_eval Box.module_eval].each do |call|
      found = scan("def a\n  x = 1\n  #{call}(\"x = 's'\")\n  x\nend\n\n#{ONE}")
      assert_equal [1], found.defs.keys, call
      assert_match(/a string or a computed name at line 3/, found.defs.fetch(1))
      assert_equal [1], scan("def a\n  x = 1\n  #{call}(code)\n  x\nend\n").defs.keys, call
      assert_empty scan("def a\n  x = 1\n  #{call}(\"def b = 1\")\n  x\nend\n").defs, call
    end
  end

  def test_a_send_by_a_computed_name_with_an_argument_may_run_a_string_in_its_def
    assert_equal [1], scan("def a(x) = box.public_send(name, x)\n").defs.keys
    assert_empty scan("def a(x) = x.public_send(name)\n").defs
    assert_empty scan("def a(x) = box.public_send(\"\#{name}=\", x)\n").defs
  end

  def test_the_block_of_a_memoized_helper_is_a_method
    text = "RSpec.describe Box do\n  let(:a) do\n    x = 1\n    x\n  end\n  let(:b) { 1 }\n  subject { |x = 1| x }\nend\n"
    assert_equal [2, 7], scan(text, "app/models/b.rb:3").defs.keys.sort
    assert_empty scan(text).defs
  end
end
