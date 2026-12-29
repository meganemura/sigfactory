# frozen_string_literal: true

require "minitest/autorun"
require_relative "transfer"

class TransferTest < Minitest::Test
  SOURCE = <<~RUBY
    class Shop
      class << self
        def load(entries)
          entries.filter_map { |item| pack(item) }.map { |row| new(**row) }.freeze
        end
      end
    end
  RUBY
  SIG = <<~RBS
    class ::Shop
      def self.pack: (untyped) -> ({ name: ::String, count: ::Integer } | nil)
      def initialize: (name: ::String, count: ::Integer) -> void
    end
  RBS

  def test_route
    assert_equal [[4, 2]], Transfer.check(SOURCE, SIG)
    assert_equal [[4, 2]], Transfer.check(SOURCE.sub(".freeze", ""), SIG)
  end

  def test_rejects_changed_flow
    [
      ["pack(item)", "other(item)"], ["pack(item)", "pack(item, 1)"],
      ["filter_map", "map"], [".map", "&.map"], ["**row", "**other"],
      ["**row", "**row, count: nil"], ["**row", "**row.merge(count: nil)"],
      ["new(**row)", "row.clear; new(**row)"], ["new(**row)", "other.new(**row)"],
      ["new(**row)", "new(**row) { 1 }"], ["class Shop", "class Other"],
      ["|row|", "|row, other|"], ["|item|", "|item, other|"]
    ].each do |before, after|
      assert_empty Transfer.check(SOURCE.sub(before, after), SIG), after
    end
  end

  def test_rejects_false_agreement
    [
      ["count: ::Integer", "count: ::String"], ["count: ::Integer", "other: ::Integer"],
      [", count: ::Integer", ""], ["| nil", "| false"], ["name: ::String", "?name: ::String"],
      ["initialize:", "other:"], ["class ::Shop", "class Other"]
    ].each do |before, after|
      assert_empty Transfer.check(SOURCE, SIG.sub(before, after)), after
    end
    assert_empty Transfer.check(SOURCE, SIG.gsub("::String", "untyped"))
  end
end
