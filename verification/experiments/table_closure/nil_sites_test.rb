# frozen_string_literal: true

require "minitest/autorun"
require_relative "nil_sites"

class NilSitesTest < Minitest::Test
  def keys(source)
    calls, origins = NilSites.index("def shop\n#{source}\nend")
    calls.values.flatten.select { _1.name == :title }.sort_by { _1.location.start_offset }.map do |call|
      origins[call.receiver.location.start_offset]
    end
  end

  def test_character_column
    calls, = NilSites.index(%q{check "🍎", item.title})
    assert calls.key?([1, 16, "title"])
  end

  def test_same_assignment
    a, b, c = keys("x = last; x.title; assert x.title; x = last; x.title")
    refute_nil a
    assert_equal a, b
    refute_equal b, c
    refute_nil c
  end

  def test_barriers
    ["eval(code)", "binding", "if yes; x = last; end", "run { x = last }",
     "x ||= last", "other(x = last)"].each do |middle|
      assert_nil keys("x = last; #{middle}; x.title").first, middle
    end
    assert_equal [nil, nil], keys("last.title; last.title")
  end
end
