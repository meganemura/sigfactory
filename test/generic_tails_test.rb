# frozen_string_literal: true

require "test_helper"
require "sigfactory/generic_tails"

# Which defs the generic tail rule reads as a write and a read of a local,
# and that it moves no line and no column.
class GenericTailsTest < Minitest::Test
  def rewrite(text) = Sigfactory::GenericTails.rewrite(text)

  def test_the_last_call_with_a_block_is_written_and_read
    found = rewrite(<<~RUBY)
      class Q
        def get
          Box.within { 1 }
        end
      end
    RUBY
    assert_equal [2], found.defs
    assert_equal "  v=Box.within { 1 };v\n", found.text.lines[2]
  end

  def test_no_column_moves_before_the_end_of_a_statement
    text = "class Q\n  def get(a)\n    a.then do |x|\n      x + 1\n    end\n  end\nend\n"
    found = rewrite(text)
    assert_equal text.lines.size, found.text.lines.size
    found.text.lines.zip(text.lines).each do |now, was|
      assert_equal was.chomp.size, now.chomp.delete_suffix(";v").size
    end
    assert_equal "    end;v\n", found.text.lines[4]
  end

  def test_a_name_the_def_holds_is_not_taken
    found = rewrite("def get(v)\n  [v].map { _1 }\nend\n")
    assert_equal "w=[v].map { _1 };w\n", found.text.lines[1]
  end

  def test_a_name_the_def_calls_is_not_taken
    # `v=Box.within { v }` would read the method v in the block as the new
    # local.
    found = rewrite("def get\n  Box.within { v + @w + w2 }\nend\n")
    assert_equal "w=Box.within { v + @w + w2 };w\n", found.text.lines[1]
  end

  def test_implicit_keyword_and_adjacent_operator_keep_their_method_binding
    ["take(v:)", "v!=1"].each do |expression|
      source = "def v = 1\ndef take(v:) = v\ndef get\n  [1].map { #{expression} }\nend\n"
      result = rewrite(source)
      assert_equal [3], result.defs
      assert_includes result.text, "w=[1].map"
      run = ->(text) { Class.new { class_eval(text) }.new.get }
      assert_equal run.call(source), run.call(result.text)
    end
  end

  def test_a_frame_observer_can_see_even_a_fresh_local
    ["local_variables", "binding.local_variables", 'eval("local_variables")', "send(:local_variables)"].each do |expression|
      source = "def get\n  [1].map { #{expression} }\nend\n"
      result = rewrite(source)
      assert_empty result.defs, expression
      assert_same source, result.text
    end
  end

  def test_the_shapes_outside_the_list_are_read_as_written
    [
      "def get = Box.within { 1 }\n",
      "def get\n  Box.within(&blk)\nend\n",
      "def get\n  Box.within { next 2 }\nend\n",
      "def get\n  [1].each { [2].each { break } }\nend\n",
      "def get\n  Box.within { 1 }\nrescue\n  2\nend\n",
      "def get\n  Box.within { 1 } # one\nend\n",
      "def get\n  x = Box.within { 1 }\nend\n",
      "def get\n  Box.within { 1 }.to_s\nend\n",
      "def get\n\tBox.within { 1 }\nend\n",
      "def get\n  1; Box.within { 1 }\nend\n"
    ].each do |text|
      found = rewrite(text)
      assert_empty found.defs, text
      assert_same text, found.text
    end
  end

  def test_map_transaction_experiment_rejects_other_calls_and_exits
    selected = ->(tail) { Sigfactory::GenericTails.rewrite("def get\n  #{tail}\nend\n", map_transaction: true) }
    ["items.map { _1 }", "transaction { 1 }"].each { |tail| assert_equal [1], selected.call(tail).defs }
    ["items.each { _1 }", "items&.map { _1 }", "transaction(key: true) { 1 }",
     "items.map { return 1 }", "transaction { throw :done }", "items.map { redo }",
     "items.map { break }", "transaction { binding }"].each do |tail|
      assert_empty selected.call(tail).defs, tail
    end
  end

  # This demonstrates the missing premise. A selector match is not a
  # dispatch certificate, even if the method text has no frame observer.
  def test_an_overridden_map_can_distinguish_a_checker_local
    items = Object.new
    def items.map(&block) = block.binding.local_variable_defined?(:v)
    source = "def get(items)\n  items.map { 1 }\nend\n"
    changed = Sigfactory::GenericTails.rewrite(source, map_transaction: true)
    run = ->(text) { Class.new { class_eval(text) }.new.get(items) }
    refute run.call(source)
    assert run.call(changed.text)
  end

  def test_nested_defs_are_each_rewritten
    found = rewrite(<<~RUBY)
      class Q
        def a
          [1].map { _1 }
        end
        def b
          [2].map { _1 }
        end
      end
    RUBY
    assert_equal [2, 5], found.defs
    assert_equal 2, found.text.scan(";v").size
  end
end
