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

  # The checker reads the last call against `-> untyped` where the rule is
  # off, and takes the element from there.
  def test_the_rule_is_on_unless_the_switch_turns_it_off
    kept = ENV.delete("SIGFACTORY_GENERIC_TAIL")
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "probe.gemspec"), "Gem::Specification.new { |s| s.name = %(probe) }")
      File.write(File.join(root, "lib/probe.rb"), "class Box\n  def names\n    [1, 2].map { |each| each.to_s }\n  end\n\n  def early(done)\n    [1, 2].map { |each| next if done; each.to_s }\n  end\nend\n")
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      types = [nil, "0"].map do |switch|
        ENV["SIGFACTORY_GENERIC_TAIL"] = switch
        status, _, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
        JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").to_h { [_1["name"], _1["type"]] }
      end
      assert_equal [{ "names" => "::Array[::String]", "early" => nil }, { "names" => "::Array[untyped]", "early" => nil }], types
    end
  ensure
    ENV["SIGFACTORY_GENERIC_TAIL"] = kept
  end
end
