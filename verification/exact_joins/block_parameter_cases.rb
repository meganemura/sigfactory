# frozen_string_literal: true

# What a block's own parameters hold, with no untyped value anywhere: an
# optional one behind another, a rest, a pair. And Hash.[] of pairs.
#
#   bin/probe verification/exact_joins/block_parameter_cases.rb
BODIES = {
  "second default" => "[[1, 2]].map { |i, j = 1| j }.first",
  "second default, other type" => "[[\"a\", \"b\"]].map { |i, j = 1| j }.first",
  "second default, hash" => "{ a: 1 }.map { |k, v = 2| v }.first",
  "second default nil" => "[[1, 2]].map { |i, j = nil| j }.first",
  "second default used" => "[[1]].map { |i, j = 1| j }.first",
  "first default" => "[[1, 2]].map { |i = 1| i }.first",
  "first default of two" => "[[1, 2]].map { |i = \"a\", j = \"b\"| i }.first",
  "second plain" => "[[1, 2]].map { |i, j| j }.first",
  "second plain missing" => "[[1]].map { |i, j| j }.first",
  "third default" => "[[1, 2, \"a\"]].map { |i, j, k = 1| k }.first",
  "rest" => "[[1, 2]].map { |i, *j| j }.first",
  "rest after a default" => "[[1, 2, 3]].map { |i, j = 1, *k| k }.first",
  "rest in front" => "[[1, \"a\"]].map { |*i, j| j }.first",
  "last after a rest" => "[[1, 2, \"a\"]].map { |i, *j, k| k }.first",
  "trailing comma" => "[[1, 2]].map { |i, | i }.first",
  "pair and default" => "[[[1, \"a\"], 2]].map { |(i, j), k = 5| k }.first",
  "each_with_index default" => "[1].each_with_index.map { |i, at = \"a\"| at }.first",
  "each_with_index extra" => "[\"a\"].each_with_index.map { |i, at, more = 1| more }.first",
  "keyword default" => "[{ a: 1 }].map { |row, a: \"b\"| a }.first",
  "lambda of rows" => "[[1, 2]].each { |i, j = \"a\"| return j }",
  "numbered" => "[[1, \"a\"]].map { _2 }.first",
  "it" => "[[1, \"a\"]].map { it }.first",
  "find with a default" => "[[1, 2]].find { |i, j = 1| j == 2 }",
  "to_h default" => "[[1, 2]].to_h { |i, j = 1| [i, j] }.values.first",
  "sum default" => "[[1, 2]].sum { |i, j = 1| j }",
  "Hash of pairs" => "Hash[[[:a, 1], [:b, 2]]].values.last",
  "Hash of a variable" => "rows = [[:a, 1], [:b, 2]]\nHash[rows].keys.last",
  "Hash of a method's pairs" => "Hash[rows].values.last",
  "Hash of a map" => "Hash[[1].map { |i| [i, \"a\"] }].values.last",
  "Hash of a zip" => "Hash[[1].zip([\"a\"])].values.last",
  "Hash of a list" => "Hash[:a, 1].values.last",
  "Hash of a splat" => "list = [:a, 1]\nHash[*list].values.last",
  "Hash of a hash" => "Hash[{ a: 1 }].values.last",
  "Hash of sorted pairs" => "Hash[{ a: 1 }.sort_by { |k, v| v }].values.last",
  "Hash of a hash's map" => "Hash[{ a: 1 }.map { |k, v| [k, v.to_s] }].values.last",
}.freeze

CASES = BODIES.map do |name, body|
  source = <<~RUBY
    class Q
      def go
    #{body.gsub(/^/, "    ")}
      end
      def rows = [[:a, 1], [:b, 2]]
    end
  RUBY
  [name, source, "Q.new.go", "Q#go"]
end.freeze
