# frozen_string_literal: true

require "test_helper"

# What a class gains from the concerns it includes, in a project read from
# its text.
class ConcernsTest < Minitest::Test
  NAMED = <<~RUBY
    module Named
      extend ActiveSupport::Concern

      KEYS = 1

      included do
        class_attribute :title
        extend Helped
        include Marked
        LATER = 2
        def mark = 1
      end

      class_methods do
        def named(value) = value
      end
    end

    module Marked
      extend ActiveSupport::Concern
      module ClassMethods
      end
    end

    module Kept
      extend ActiveSupport::Concern
      include Named
      module ClassMethods
        def kept = 1
      end
    end
  RUBY

  def test_a_class_gains_what_each_concern_gives_in_the_order_they_run
    box = applied(NAMED, "class Box\n  include Kept\n  extend Own\n  def mark = 2\nend\n").fetch("Box")

    assert_equal %w[::Named::ClassMethods ::Marked::ClassMethods ::Kept::ClassMethods Helped Own], box.extends.map(&:path)
    assert_equal %w[Marked Kept], box.includes.map(&:path)
    assert_equal [["mark", false], ["title", false], ["title=", false], ["title?", false], ["title", true], ["title=", true], ["title?", true]],
                 box.defined_methods.map { [_1.name, _1.singleton] }
  end

  def test_a_concern_waits_and_the_block_is_gone
    spaces = applied(NAMED)

    assert_equal %w[Kept Kept::ClassMethods Marked Marked::ClassMethods Named Named::ClassMethods], spaces.keys.sort
    assert_equal ["ActiveSupport::Concern"], spaces.fetch("Kept").extends.map(&:path)
    assert_equal %w[KEYS LATER], spaces.fetch("Named").constants, "a constant belongs to where it is written"
    assert_equal ["named"], spaces.fetch("Named::ClassMethods").defined_methods.map(&:name)
  end

  def test_a_module_that_is_no_concern_gains_as_a_class_does
    spaces = applied(NAMED, "module Plain\n  include Marked\nend\nclass Box\n  include Plain\nend\n")

    assert_equal ["::Marked::ClassMethods"], spaces.fetch("Plain").extends.map(&:path)
    assert_empty spaces.fetch("Box").extends
  end

  def test_a_module_that_extends_no_concern_gives_nothing
    spaces = applied("module Named\n  module ClassMethods\n  end\n  included do\n    attr_reader :a\n  end\nend\n", "class Box\n  include Named\nend\n")

    assert_empty spaces.fetch("Box").extends
    assert_empty spaces.fetch("Box").defined_methods
  end

  def test_concerns_that_include_each_other_end
    text = %w[A B].zip(%w[B A]).map { |name, other| "module #{name}\n  extend ActiveSupport::Concern\n  include #{other}\n  module ClassMethods\n  end\nend\n" }.join

    assert_equal %w[::B::ClassMethods ::A::ClassMethods], applied(text, "class Box\n  include A\nend\n").fetch("Box").extends.map(&:path)
  end

  private

  def applied(*texts)
    outlines = texts.flat_map { Sigfactory::Outline.of(_1, concerns: true) }
    names = outlines.map(&:name)
    resolve = ->(reference, known) { Sigfactory::Signatures.resolve(reference, known) }
    Sigfactory::Concerns.applied(outlines, ->(name) { names.include?(name) }, resolve).to_h { [_1.name, _1] }
  end
end
