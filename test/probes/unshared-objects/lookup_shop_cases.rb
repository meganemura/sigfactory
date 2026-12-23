# frozen_string_literal: true

# A class found by a name that a text shows in part, or on which the text
# calls what no class answers (UnsharedObjects). Each class has a method that
# a library's code names too, so it has a type only where no library holds an
# object of the class. NOTE is the class. See shop_cases.rb.
OWN = "class NOTE\n  def self.one = new.call(1)\n  def call(item) = @kept = item\nend\n"
INSIDE = "module SpaceNOTE\n  class NOTE\n    def self.one = new.call(1)\n    def call(item) = @kept = item\n  end\nend\n"
# label => [the file of the class, other files, what the method may get]
WAYS = {
  "control" => [OWN, "", "1"],
  "another ending" => [OWN, "class UsesNOTE\n  def go(name) = \"\#{name}Controller\".constantize.new.call(:odd)\nend\n", "1"],
  "another path" => [INSIDE, "class UsesNOTE\n  def go(name) = \"Store::Items::\#{name}\".constantize.new.call(:odd)\nend\n", "1"],
  "a call that raises" => [OWN, "class UsesNOTE\n  def go(name) = keep(name.constantize.unheard(name))\n  def keep(one) = one.call(:odd)\nend\n", "1"],
  "its ending" => [OWN, "class UsesNOTE\n  def go(name) = \"\#{name}NOTE\".constantize.new.call(:odd)\nend\n", ":odd"],
  "a second name with the ending" => [OWN, "class UsesNOTE\n  NOTEController = ::NOTE\n  def go(name) = \"\#{name}Controller\".constantize.new.call(:odd)\nend\n", ":odd"],
  "an object under the ending" => [OWN, "class UsesNOTE\n  NOTEController = ::NOTE.new\n  def go(name) = \"\#{name}Controller\".constantize.call(:odd)\nend\n", ":odd"],
  "its path" => [INSIDE, "class UsesNOTE\n  def go(name) = \"SpaceNOTE::\#{name}\".constantize.new.call(:odd)\nend\n", ":odd"],
  "a path through a class below" => [INSIDE.sub("module Space", "class Space"), "class BelowNOTE < SpaceNOTE\n  def go(name) = \"BelowNOTE::\#{name}\".constantize.new.call(:odd)\nend\n", ":odd"],
  "a path through a module that includes it" => [INSIDE, "module BelowNOTE\n  include SpaceNOTE\n  def self.go(name) = \"BelowNOTE::\#{name}\".constantize.new.call(:odd)\nend\n", ":odd"],
  "a path through a second name" => [INSIDE, "module BelowNOTE\n  Shelf = SpaceNOTE\n  def self.go(name) = \"BelowNOTE::Shelf::\#{name}\".constantize.new.call(:odd)\nend\n", ":odd"]
}.freeze
ROWS = WAYS.each_with_index.map do |(label, texts), at|
  note = "Found#{("a".."z").to_a.fetch(at)}"
  [label, note, *texts.map { _1.gsub("NOTE", note) }]
end.freeze
file = ->(text) { ["app/models/#{text[/^(?:module|class) (\w+)/, 1].gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rb", text] }
SHOP = { "write" => ROWS.flat_map { |_, _, *texts, _| texts.reject(&:empty?).map(&file) }.to_h }.freeze
CASES = ROWS.map { |label, note, own, _, value| [label, nil, value, "#{"Space#{note}::" if own.include?("Space#{note}")}#{note}#call(item)"] }.freeze
