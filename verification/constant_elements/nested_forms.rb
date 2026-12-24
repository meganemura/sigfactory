# frozen_string_literal: true

# A list or a table in a list or a table, and classes with type parameters. For shop_groups.rb.
page = ->(body) { { "app/services/zpage.rb" => "class Zpage\n#{body}end\n" } }
[
  ["nested list of strings", page["  ZA = [[\"a\"], [\"b\"]].freeze\n  def za = ZA.first\n"], "Zpage"],
  ["nested table of strings", page["  ZA = { \"a\" => { b: 1 } }.freeze\n  def za = ZA[\"a\"]\n"], "Zpage"],
  ["table of lists", page["  ZA = { \"a\" => [\"b\"] }.freeze\n  def za = ZA[\"a\"]\n"], "Zpage"],
  ["list of made lists", page["  ZA = [Array.new(2), Hash.new].freeze\n  def za = ZA.first\n"], "Zpage"],
  ["list of generic classes", page["  ZA = [Array, Hash, Set].freeze\n  def za = ZA.first\n"], "Zpage"],
  ["list of made sets", page["  ZA = [Set.new([1]), Set.new].freeze\n  def za = ZA.first\n"], "Zpage"],
]
