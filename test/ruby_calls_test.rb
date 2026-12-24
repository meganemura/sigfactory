# frozen_string_literal: true

require "test_helper"
require "ripper"
require "sigfactory/names/ruby_calls"

# The names Ruby itself may call a method by. Each name here was seen to
# run a private method of an object on Ruby 3.4.10.
class RubyCallsTest < Minitest::Test
  C = Sigfactory::RubyCalls

  def test_a_name_that_rubys_c_code_calls_counts
    %w[coerce exception call _dump marshal_load to_str to_ary to_hash each method_missing respond_to_missing? inherited hash eql?].each do |name|
      assert C.may_call?(name), name
    end
  end

  # Ripper runs a private `on_ident` of its subclass. on_ignored_sp names a
  # token that its lexer makes, and no parser calls it.
  def test_an_event_of_ripper_counts
    assert_equal ["on_ignored_sp"], (Ripper::EVENTS.map { "on_#{_1}" } | ["on_ignored_sp"]).reject { C.may_call?(_1) }
    refute C.may_call?("on_order_created")
  end

  def test_an_operator_counts_by_its_form
    %w[+ <=> == [] []= =~ ! -@ `].each { assert C.may_call?(_1.to_sym), _1 }
  end

  def test_a_name_ruby_holds_nowhere_does_not_count
    %w[stow render_rejection sort_ips set_authenticated_by save].each { refute C.may_call?(_1), _1 }
  end

  def test_initialize_is_read_by_the_calls_of_new
    refute C.may_call?("initialize")
  end

  # `$stdout = Writer.new; puts` runs write(text), and refuses
  # write(key:) with an ArgumentError before its body.
  def test_a_call_from_c_misses_a_required_keyword
    refute C.may_run?("write", %w[req keyreq key])
    assert C.may_run?("write", %w[req key keyrest])
    refute C.may_run?("stow", %w[req])
  end

  # Raising hands detailed_message its highlight:, and Enumerable each
  # what to_a got.
  def test_a_name_that_c_hands_keywords_counts_with_one
    %w[detailed_message each call warn].each { assert C.may_run?(_1, %w[keyreq]), _1 }
  end
end
