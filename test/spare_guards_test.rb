# frozen_string_literal: true

require "test_helper"
require "sigfactory/spare_guards"

# Which defs end with a `&.`, and which types have no nil. That a guard on a
# type with nil keeps the def's type is a case of test/probes/spare-guards.
class SpareGuardsTest < Minitest::Test
  def found(text) = Sigfactory::SpareGuards.scan(text).map(&:to_h)

  def test_a_def_whose_one_exit_is_a_guarded_call
    text = <<~RUBY
      class Order
        def renamed = email&.gsub("@", "-")

        def first_line
          note
          lines
            &.first
        end
      end
    RUBY
    assert_equal [{ line: 2, call: 2, name: "gsub" }, { line: 4, call: 6, name: "first" }], found(text)
  end

  def test_another_exit_or_another_value_is_not_read
    ["def a = b.c", "def a = b&.c || d", "def a = [b&.c]", "def a\n  return 1 if d\n  b&.c\nend", "def a\n  b&.c\nrescue\n  1\nend", "b&.c", "def a = b&.c; def d = e&.f"].each { |text| assert_empty found(text), text }
  end

  def test_only_an_object_of_a_class_is_never_nil
    ["::String", "::Shop::Order", "::Array[::String | nil]", "(::String | ::Integer)"].each { |type| assert Sigfactory::SpareGuards.never_nil?(type), type }
    [nil, "untyped", "(::String | nil)", "nil", "top", "self", "::Object", "::Kernel", "::_Reader", "T", "bool"].each { |type| refute Sigfactory::SpareGuards.never_nil?(type), type.inspect }
  end
end
