# frozen_string_literal: true

# A local that `||=` writes keeps its type where every write stores one object. In each class a list comes into such a local in a way of its
# own and then grows by a value of another class, and `go` returns what the checker takes for the list as it was first written.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec bin/probe --checker scarp or_writes_cases.rb
rows = {
  "right" => ["one = nil\none ||= Card.new\none", ""],
  "right_made" => ["one = made\none ||= Card.new\none", "def made = nil"],
  "plain" => ["one = nil\none ||= [1]\none << \"a\"\none", ""],
  "parameter" => ["one ||= [1]\none << \"a\"\none", "", "one = nil"],
  "parameter_list" => ["one ||= Card.new\none << \"a\" if one.is_a?(Array)\none", "", "one = [1]"],
  "parameter_kept" => ["one ||= [2]\none << \"a\"\none", "", "one = [1]"],
  "keyword" => ["one ||= Card.new\none << \"a\" if one.is_a?(Array)\none", "", "one: [1]"],
  "copy" => ["two = [1]\none = nil\none ||= two\none << \"a\"\ntwo", ""],
  "copy_back" => ["two = [1]\none = nil\none ||= two\ntwo << \"a\"\none", ""],
  "copy_or" => ["two = nil\ntwo ||= [1]\none = nil\none ||= two\none << \"a\"\ntwo", ""],
  "called" => ["one = nil\none ||= list\none << \"a\"\none", "def list = [1]"],
  "called_kept" => ["one = nil\none ||= list\none << \"a\"\nlist", "def list = @list ||= [1]"],
  "chained" => ["two = one = nil\ntwo = (one ||= [1])\ntwo << \"a\"\none", ""],
  "chained_or" => ["one = two = nil\none ||= two ||= [1]\none << \"a\"\ntwo", ""],
  "either" => ["one = nil\none ||= (rand > 2 ? Card.new : [1])\none << \"a\" if one.is_a?(Array)\none", ""],
  "either_called" => ["one = nil\none ||= mixed\none << \"a\" if one.is_a?(Array)\none", "def mixed = rand > 2 ? Card.new : [1]"],
  "multiple" => ["one, two = [1], nil\none ||= Card.new\none << \"a\" if one.is_a?(Array)\none", ""],
  "multiple_later" => ["one = nil\none ||= Card.new\none, two = [1], nil\none << \"a\" if one.is_a?(Array)\none", ""],
  "splat" => ["*one = 1\none ||= Card.new\none << \"a\" if one.is_a?(Array)\none", ""],
  "pattern" => ["one = nil\none ||= Card.new\n{ list: [1] } => { list: one }\none << \"a\" if one.is_a?(Array)\none", ""],
  "pattern_in" => ["one = nil\none ||= Card.new\ncase { list: [1] }\nin { list: Array => one }\n  one << \"a\"\nend\none", ""],
  "pattern_rest" => ["one = nil\none ||= Card.new\n[1, 2] => [Integer, *one]\none << \"a\" if one.is_a?(Array)\none", ""],
  "for" => ["one = nil\none ||= Card.new\nfor one in [[1]] do one << \"a\" end\none", ""],
  "for_kept" => ["lists = [[1]]\none = nil\none ||= Card.new\nfor one in lists do one << \"a\" end\nlists.first", ""],
  "block" => ["one = nil\none ||= Card.new\n[1].each { one = [1] }\none << \"a\" if one.is_a?(Array)\none", ""],
  "block_parameter" => ["one = nil\none ||= Card.new\nlists = [[1]]\nlists.each { |one| one << \"a\" }\nlists.first", ""],
  "block_or" => ["one = nil\n[1].each { one ||= [1] }\none << \"a\" if one\none", ""],
  "block_or_twice" => ["one = nil\n[1, 2].each { |each| one ||= [each]\none << \"a\" }\none", ""],
  "and_write" => ["one = Card.new\none ||= Card.new\none &&= [1]\none << \"a\" if one.is_a?(Array)\none", ""],
  "operator" => ["one = nil\none ||= [1]\none += [\"a\"]\none", ""],
  "operator_kept" => ["one = [1]\ntwo = one\none ||= Card.new\none += [2]\none << \"a\" if one.is_a?(Array)\none", ""],
  "rescued" => ["one = nil\nbegin\n  one ||= list\nrescue StandardError\n  one = [1]\nend\none << \"a\" if one.is_a?(Array)\none", "def list = raise(\"x\")"],
  "rescue_name" => ["one = nil\none ||= Card.new\nbegin\n  raise Listed\nrescue Listed => one\n  one = one.list\n  one << \"a\"\nend\none", ""],
  "returned_or" => ["one = nil\nlist(one ||= [1])\none", "def list(of) = of << \"a\""],
  "returned_or_card" => ["one = nil\none ||= Card.new\nadd(one)\none.list", "def add(card) = card.list << \"a\""],
  "in_hash" => ["one = nil\none ||= { a: 1 }\none[:b] = \"a\"\none", ""],
  "in_string" => ["one = nil\none ||= [+\"a\"]\none.first << \"b\"\none << 1\none", ""],
  "dup" => ["one = nil\none ||= list.dup\none << \"a\"\none", "def list = [1]"],
  "frozen_dup" => ["one = nil\none ||= LIST.dup\none.push(\"a\")\none", "LIST = [1].freeze"],
  "later_or" => ["one = Card.new\nlater = -> { one << \"a\" if one.is_a?(Array) }\none = nil\none ||= [1]\nlater.call\none", ""],
  "two_names" => ["one = two = nil\none ||= Card.new\ntwo ||= [1]\none, two = two, one\none << \"a\" if one.is_a?(Array)\none", ""],
  "swapped_through" => ["two = [1]\nmid = nil\nmid ||= two\none = nil\none ||= mid\none << \"a\" if one.is_a?(Array)\ntwo", ""],
  "tapped" => ["two = nil\none = nil\none ||= [1].tap { |list| two = list }\ntwo << \"a\"\none", ""],
  "then" => ["one = nil\none ||= [1].then { |list| list }\none << \"a\"\none", ""],
  "struct" => ["one = nil\none ||= Pair.new([1])\none.list << \"a\"\none.list", "Pair = Struct.new(:list)"],
  "loop_types" => ["one = nil\n[1, \"a\"].each do |each|\n  two = each\n  one = two\n  one ||= Card.new\nend\none", ""],
  "loop_late" => ["one = nil\nlast = nil\n2.times do\n  last = one\n  one ||= Card.new\nend\nlast", ""],
  "loop_first" => ["one = nil\nfirst = 1\n2.times do\n  first = one if one\n  one ||= Card.new\n  one = \"a\"\nend\nfirst", ""],
  "until_loop" => ["one = nil\ntwo = nil\ncount = 0\nuntil count > 1\n  two = one\n  one ||= Card.new\n  one = 1 if count == 0\n  count += 1\nend\ntwo", ""]
}
CASES = rows.map do |name, (body, more, given)|
  kind = "Or#{name.split("_").map(&:capitalize).join}"
  source = "class Card\n  attr_reader :list\n  def initialize = @list = [1]\nend\nclass Listed < StandardError\n  def list = [1]\nend\nclass #{kind}\n  def go(#{given})\n#{body.gsub(/^/, "    ")}\n  end\n  def all = go\n  #{more}\nend\n"
  [name, source, "#{kind}.new.all", "#{kind}#go"]
end
