# A library's method that the project defines too, reached by syntax that
# writes no call of its name, and lists that a call made, filled by code that
# the list's own names do not show. None needs a switch.
#
#   bundle exec bin/probe PATH/implicit_cases.rb
Q = ->(body) { "class Q\n#{body.gsub(/^/, "  ")}\nend\n" }
CASES = [
  ["control: count written", "class Array\n  def count(*) = :s\nend\n#{Q.("def get = [1].count")}", "Q.new.get", "Q#get"],
  ["hash: [] by ||=", "class Hash\n  def [](k) = :s\nend\n#{Q.("def get\n  h = { a: 1 }\n  h[:a] ||= 2\nend")}", "Q.new.get", "Q#get"],
  ["hash: [] by &&=", "class Hash\n  def [](k) = :s\n  def []=(k, v)\n  end\nend\n#{Q.("def get\n  h = { a: 1 }\n  (h[:a] &&= 2).to_s.size\nend")}", "Q.new.get", "Q#get"],
  ["hash: [] by +=", "class Hash\n  def [](k) = 1.5\nend\n#{Q.("def get\n  h = { a: 1 }\n  h[:a] += 2\nend")}", "Q.new.get", "Q#get"],
  ["array: deconstruct by in", "class Array\n  def deconstruct = [:s]\nend\n#{Q.("def get\n  case [1]\n  in [a] then a\n  end\nend")}", "Q.new.get", "Q#get"],
  ["hash: deconstruct_keys by in", "class Hash\n  def deconstruct_keys(_) = { a: :s }\nend\n#{Q.("def get\n  case { a: 1 }\n  in { a: } then a\n  end\nend")}", "Q.new.get", "Q#get"],
  ["hash: deconstruct_keys by =>", "class Hash\n  def deconstruct_keys(_) = { a: :s }\nend\n#{Q.("def get\n  { a: 1 } => { a: }\n  a\nend")}", "Q.new.get", "Q#get"],
  ["integer: - by a sign", "class Integer\n  def -@ = :s\nend\n#{Q.("def get(n = 1.succ) = -n")}", "Q.new.get", "Q#get"],
  ["string: ! written not", "class String\n  def ! = :s\nend\n#{Q.("def get(n = \"a\".dup) = (not n)")}", "Q.new.get", "Q#get"],
  ["string: != by ==", "class String\n  def !=(o) = :s\nend\n#{Q.("def get(n = \"a\".dup) = n != \"b\"")}", "Q.new.get", "Q#get"],
  ["range: each by for", "class Range\n  def each = yield(:s)\nend\n#{Q.("def get\n  v = nil\n  for v in (1..2) do end\n  v\nend")}", "Q.new.get", "Q#get"],
  ["map over each of an Enumerable", "require \"set\"\nclass Set\n  def each = yield(:s)\nend\n#{Q.("def get = Set[1].map { |v| v }")}", "Q.new.get", "Q#get"],
  ["struct member by op-assign", "S1 = Struct.new(:a)\nclass Struct\n  def fetch(*) = :s\nend\n#{Q.("def get = [1].fetch(0)")}", "Q.new.get", "Q#get"],
  ["string: =~ named capture", "class String\n  def =~(o) = :s\nend\n#{Q.("def get(n = \"a\".dup) = n =~ /a/")}", "Q.new.get", "Q#get"],
  ["string: % ", "class String\n  def %(o) = :s\nend\n#{Q.("def get = \"%d\" % 1")}", "Q.new.get", "Q#get"],
  ["array: first by &:", "class Array\n  def first(*) = :s\nend\n#{Q.("def get = [[1]].map(&:first)")}", "Q.new.get", "Q#get"],
  ["array: first by a method object", "class Array\n  def first(*) = :s\nend\n#{Q.("def get = [1].method(:first).call")}", "Q.new.get", "Q#get"],
  ["array: first by public_send", "class Array\n  def first(*) = :s\nend\n#{Q.("def get = [1].public_send(:first)")}", "Q.new.get", "Q#get"],
  ["array: first by a safe call", "class Array\n  def first(*) = :s\nend\n#{Q.("def get(l = [1]) = l&.first")}", "Q.new.get", "Q#get"],
  ["array: first after an alias", "class Array\n  alias_method :first, :inspect\nend\n#{Q.("def get = [1].first")}", "Q.new.get", "Q#get"],
  ["array: core method on an own subclass", "class L < Array\n  def first(*) = :s\nend\n#{Q.("def make = L.new([1])\ndef get = make.first")}", "Q.new.get", "Q#get"],
  ["list: a call's, filled by the caller", Q.("def list = @list\ndef initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add = list.unshift(5)"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, filled in a block of tap", Q.("def initialize = (@list = \"a,b\".split(\",\").tap { |l| l.unshift(5) })\ndef get = @list.first"), "Q.new.get", "Q#get"],
  ["list: a call's, filled by a helper", Q.("def initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add = fill(@list)\nprivate def fill(l) = l.unshift(5)"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, filled by its slice assign", Q.("def initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add = (@list[0, 1] = [5])"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, filled by multiple assignment", Q.("def initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add\n  @list[0], _x = 5, 6\nend"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, filled by map!", Q.("def initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add = @list.map!(&:to_sym)"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, filled by op-assign", Q.("def initialize = (@h = %w[a].to_h { |v| [v, 1] })\ndef get = @h[\"a\"]\ndef add = (@h[\"a\"] = @h[\"a\"].to_s)"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a call's, by for", Q.("def initialize = (@list = \"a,b\".split(\",\"))\ndef get = @list.first\ndef add\n  for @list[0] in [5] do end\nend"), "q = Q.new; q.add; q.get", "Q#get"],
  ["list: a string changed to another class? never", Q.("def initialize = (@s = \"a\".dup)\ndef get = @s.replace(\"b\")"), "Q.new.get", "Q#get"],
  ["memo: ends by an own alias", Q.("def set = (@y = :s)\ndef get = @y ||= \"all\".dup\nalias read get"), "q = Q.new; q.set; q.read", "Q#get"],
  ["memo: false kept", Q.("def set = (@y = false)\ndef get = @y ||= \"all\".dup"), "q = Q.new; q.set; q.get", "Q#get"]
]
