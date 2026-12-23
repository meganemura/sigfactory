# frozen_string_literal: true

# What SafeNavigation says a condition gives on a nil is what Ruby and
# Active Support give there.
require "test_helper"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/object/inclusion"
require "active_support/core_ext/object/try"
require "hegel"
require "sigfactory/safe_navigation"

class SafeNavigationTest < Minitest::Test
  include Hegel::Syntax::Methods

  STARTS = ["order&.status", "order.try(:status)", "order&.coupon&.code", "order&.total(1)", "order&.lines { it }"].freeze
  STEPS = [".present?", ".blank?", ".presence", ".nil?", ".to_s", ".to_i", ".to_a", ".empty?", ".size", ".in?(%w[open paid])", ".in?([nil, 1])",
           ".unknown?", ".zero?", ".positive?", "&.open?", ".include?(nil)", ".strip"].freeze
  ENDS = ["", " == \"open\"", " != \"open\"", " == nil", " != nil", " > 0", " <= 1.5", " == other", " == \"\"", " == []"].freeze

  def nodes(text) = Prism.parse("order = other = nil\n#{text}").value.statements.body.last

  def test_a_nil_gives_what_ruby_gives
    Hegel.test(test_cases: 300) do |tc|
      text = tc.draw(sampled_from(STARTS)) + tc.draw(arrays(sampled_from(STEPS), max_size: 3)).join + tc.draw(sampled_from(ENDS))
      text = "%w[open paid].include?(#{text})" if tc.draw(booleans)
      text = "!(#{text})" if tc.draw(booleans)
      on_nil, receivers = Sigfactory::SafeNavigation.new([]).settled(nodes(text))
      # It may speak of a later `&.` alone, whose receiver is no nil here.
      next unless receivers&.map(&:slice)&.include?("order")

      order = other = nil
      assert_equal on_nil, eval("#{text} ? true : false", binding), text
      assert_nil other || order
    end
  end

  def test_the_common_guards_are_settled
    safe = Sigfactory::SafeNavigation.new(["class Money\n  def ==(other) = true\nend"])
    ["order&.note.present?", "order&.status == \"open\"", "order&.total.to_i > 0", "%w[open].include?(order&.status)", "order.try(:coupon)"]
      .each { assert_equal false, safe.settled(nodes(_1))&.first, _1 }
    ["order&.note.blank?", "order&.status != \"open\"", "!order&.open?", "order&.note.nil?"].each { assert_equal true, safe.settled(nodes(_1))&.first, _1 }
  end

  def test_what_the_text_does_not_say_is_open
    safe = Sigfactory::SafeNavigation.new([])
    ["order&.status == other", "order.status == \"open\"", "(order = other)&.open?", "order&.status == \"\#{other}\"", "ready?(order&.status)",
     "order&.lines&.any? { _1&.open? } == other"].each { assert_nil safe.settled(nodes(_1)), _1 }
  end

  def test_a_method_the_app_writes_for_every_object_is_open
    ["class NilClass\n  def present? = true\nend", "module Loud\n  def present? = true\nend", "def present? = true",
     "Object.class_eval do\n  def present? = true\nend", "Object.define_method(:present?) { true }", "class NilClass\n  alias present? nil?\nend"].each do |text|
      assert_nil Sigfactory::SafeNavigation.new([text]).settled(nodes("order&.note.present?")), text
    end
  end
end
