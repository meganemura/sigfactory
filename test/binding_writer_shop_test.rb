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
    end
  RUBY

  def test_a_loaded_library_that_may_write_through_a_block_is_named
    Shop.require!(self)
    Dir.mktmpdir { |outside| Dir.mktmpdir { |dir| check(outside, dir) } }
  end

  def check(outside, dir)
    File.write(File.join(outside, "frames.rb"), "module Frames\n  def self.run(&block) = block.binding.local_variable_set(:size, nil)\nend\n")
    Shop.copy(dir, database: true)
    facts = -> { JSON.parse(File.read(File.join(dir, ".sigfactory/facts.json")))["binding_writer"] }
    total = lambda do
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      File.read(File.join(dir, "sig/sigfactory/tally.rbs"))[/def total: .*-> (.*)/, 1]
    end
    File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
    File.write(File.join(dir, "app/models/tally.rb"), ORDER)
    assert_equal "::Integer", total.call
    assert_nil facts.call

    File.write(File.join(dir, "config/initializers/frames.rb"), "require #{File.join(outside, "frames.rb").inspect}\n")
    assert_equal "untyped", total.call
    assert_equal "frames frames.rb:2", facts.call

    # A class in a variable: only the method itself says that a Proc answers it.
    File.write(File.join(outside, "frames.rb"), "module Frames\n  [Proc, Method].each { |type| type.class_eval { def clear = binding.local_variable_set(:size, nil) } }\n  def self.run(&block) = block.clear\nend\n")
    File.write(File.join(dir, "config/initializers/frames.rb"), "# The library changed.\n", mode: "a")
    assert_equal "untyped", total.call
    assert_equal "frames frames.rb:2", facts.call
  end
end
