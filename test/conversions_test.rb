# frozen_string_literal: true

require "test_helper"
require "sigfactory/conversions"

class ConversionsTest < Minitest::Test
  def strange(text) = Sigfactory::Conversions.strange("app/models/box.rb" => text).keys

  def test_a_conversion_that_plainly_gives_another_class
    {
      "Struct.new(:to_i)" => %w[to_i], "Data.define(:amount, :to_s)" => %w[to_s], "OpenStruct.new(to_i: \"raw\")" => %w[to_i],
      "attr_reader :to_f" => %w[to_f], "define_method(\"to_d\") { 1 }" => %w[to_d], "alias to_i label" => %w[to_i], "alias_method :to_s, :code" => %w[to_s],
      "def to_i = \"many\"" => %w[to_i], "def to_s\n  return :none if empty?\n  name\nend" => %w[to_s], "def to_s = open? ? :open : name" => %w[to_s],
      "def to_f = 1" => %w[to_f], "def method_missing(*) = self" => %w[to_i to_f to_d]
    }.each { |text, names| assert_equal names, strange(text), text }
  end

  def test_what_shows_no_other_class
    [
      "def to_s = name", "def to_s\n  parts = [first, last]\n  parts.join(\" \")\nend", "def to_i = cents / 100", "def to_i = 3", "def to_s = nil", "def to_s = \"\#{a} b\"",
      "list.map(&:to_i)", "list.map(:to_i)", "value.send(:to_i)", "value.respond_to?(:to_d)", "delegate :to_s, :to_i, to: :name", "alias to_s inspect",
      "def label = :none", "def method_missing(name, *) = super", "value.to_i", "\"to_i of it\""
    ].each { |text| assert_empty strange(text), text }
  end
end
