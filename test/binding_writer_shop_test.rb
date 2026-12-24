# frozen_string_literal: true

require "test_helper"

# A library file that the booted app loaded and that takes the Binding of a
# caller's block can write a local of the app's by its name, so the facts name
# the place, and a local's type then rests on no list of its writes.
class BindingWriterShopTest < Minitest::Test
  ORDER = <<~RUBY
    class Tally
      def total
        size = 1
        Frames.run { size }
        size
      end

      # Its frame holds no block, so no Proc has its Binding.
      def alone
        size = 1
        size
      end

      # The block stands in a string of code.
      def coded
        size = 1
        eval("Frames.run { 1 }")
        size
      end
    end
  RUBY

  def test_a_loaded_library_that_may_write_through_a_block_is_named
    Shop.require!(self)
    Dir.mktmpdir { |outside| Dir.mktmpdir { |dir| check(outside, dir) } }
  end

  def check(outside, dir)
    File.write(File.join(outside, "frames.rb"), "module Frames\n  def self.run(&block) = block.binding.local_variable_set(:size, nil)\nend\n")
    Shop.copy(dir, database: true)
    facts = -> { JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json"))).values_at("binding_writer", "block_binding_writer") }
    total = lambda do
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      File.read(File.join(dir, "sig/sigfactory/tally.rbs")).scan(/def (?:total|alone|coded): .*-> (.*)/).flatten
    end
    File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
    File.write(File.join(dir, "app/models/tally.rb"), ORDER)
    assert_equal %w[::Integer ::Integer ::Integer], total.call
    assert_equal [nil, nil], facts.call

    File.write(File.join(dir, "config/initializers/frames.rb"), "require #{File.join(outside, "frames.rb").inspect}\n")
    assert_equal %w[::Integer untyped untyped], total.call
    assert_equal [nil, "frames frames.rb:2"], facts.call

    # A library that names a TracePoint may have the Binding of any frame.
    File.write(File.join(outside, "frames.rb"), "module Frames\n  def self.run(&block) = TracePoint.trace(:line) { _1.binding.local_variable_set(:size, nil) }\nend\n")
    File.write(File.join(dir, "config/initializers/frames.rb"), "# The library traces.\n", mode: "a")
    assert_equal %w[untyped untyped untyped], total.call
    assert_equal ["frames frames.rb:2", nil], facts.call

    # A class in a variable: only the method itself says that a Proc answers it.
    File.write(File.join(outside, "frames.rb"), "module Frames\n  [Proc, Method].each { |type| type.class_eval { def clear = binding.local_variable_set(:size, nil) } }\n  def self.run(&block) = block.clear\nend\n")
    File.write(File.join(dir, "config/initializers/frames.rb"), "# The library changed.\n", mode: "a")
    assert_equal %w[::Integer untyped untyped], total.call
    assert_equal [nil, "frames frames.rb:2"], facts.call
  end
end
