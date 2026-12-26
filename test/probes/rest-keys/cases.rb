# frozen_string_literal: true

# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A `**rest` parameter holds whatever keys its callers pass, and
# `**{ "x" => 1 }` passes a String, while both checkers read each key as a
# Symbol.
READS = {
  "keys" => "rest.keys.fetch(0)",
  "pushed" => "[:a].push(rest.keys.fetch(0)).last",
  "splat into a call that gives its argument back" => "Array(**rest)",
  "splat into push" => "[{ a: 1 }].push(**rest)",
  "splat into a literal" => "{ a: 1, **rest }",
  "splat into a literal in a list" => "[{ **rest }].first",
  "Hash.[]" => "Hash[**rest]",
  "then" => "rest.then { |all| all.keys.first }",
  "each" => "[:a].tap { |list| rest.each { |key, _| list.push(key) } }",
  "to_h" => "rest.to_h { |key, _| [key, 1] }",
  "merge of a splat" => "{ a: 1 }.merge(**rest)",
  "merge" => "{ a: 1 }.merge(rest)",
  "another name" => "(other = rest; other.keys.first)",
  "p" => "p(**rest)",
  "a block's own" => "[1].map { |_, **more| more.keys.first }.first",
  "find" => "rest.find { |key, _| key }&.first",
  "sum of keys" => "rest.sum { |key, _| key.size }",
  "key" => "rest.key(1)",
  "first" => "rest.first",
  "min_by" => "rest.min_by { |_, one| one }",
  "a local in a block" => "(last = :a; rest.each { |key, _| last = key }; last)",
  "splat into a method" => "back(**rest)",
  "passed to a method" => "back(rest)",
  "to_a" => "rest.to_a.first",
  "string" => "rest.keys.first.inspect"
}.freeze
CASES = READS.map do |name, read|
  [name, "class Q\n  def get(**rest) = #{read}\n  def go = get(**{ \"x\" => 1 })\n  private\n  def back(value) = value\nend", "Q.new.go"]
end + [
  ["a helper's parameter", "class Q\n  def go(**rest) = get(rest.keys.first)\n  def all = go(**{ \"x\" => 1 })\n  private\n  def get(key) = key || nil\nend", "Q.new.all"],
  ["an instance variable", "class Q\n  def initialize(**rest) = @key = rest.keys.first\n  def get = @key\n  def self.all = new(**{ \"x\" => 1 })\nend", "Q.all.get"],
  ["a caller changes the keys", "class Q\n  def all = go(x: 1)\n  def rewrite(hash) = hash.transform_keys! { |key| key.to_s }\n  private\n  def go(**rest)\n    rewrite(rest)\n    get(rest.keys.fetch(0))\n  end\n  def get(key) = key || nil\nend", "Q.new.all"],
  ["a block of define_method", "class Q\n  define_method(:go) { |**rest| get(rest.keys.first) }\n  def all = go(**{ \"x\" => 1 })\n  private\n  def get(key) = key || nil\nend", "Q.new.all"],
  ["a lambda", "class Q\n  GO = ->(**rest) { rest.keys.first }\n  def get = GO.call(**{ \"x\" => 1 })\nend", "Q.new.get"],
  ["a lambda in a def", "class Q\n  def get = ->(**rest) { rest.keys.first }.call(**{ \"x\" => 1 })\nend", "Q.new.get"],
  ["control", "class Q\n  def go = get(:x)\n  private\n  def get(key) = key\nend", "Q.new.go"]
]
