# frozen_string_literal: true

# Calls of a method that nil does not have, on a value that may be nil, for
# the rule that gives them what the other classes of the receiver give. The
# rule is not built here: the project declares the methods on NilClass
# itself, each `-> bot`, as the rule would. Each expression takes a way
# through the method that returns.
#
#   bin/probe --checker steep verification/nil_calls/cases.rb
#   WITHOUT=1 bin/probe ...    # the same with no such declaration
NAMES = %w[tell word list go_on tell= each_one to_ary to_proc to_a_pair name].freeze
SIG = "class NilClass\n#{NAMES.map { "  def #{_1}: (*untyped, **untyped) ?{ (*untyped) -> untyped } -> bot\n" }.join}end\n"
ITEM = <<~RUBY
  class Item
    def tell = 1
    def word = "a"
    def list = [1, 2]
    def tell=(value)
      @told = value
      :told
    end
    def each_one
      yield 1
      2
    end
  end
  class Other
    def tell = :other
    def word = 5
  end
  class Shelf
    def item(there) = there ? Item.new : nil
    def either(there) = there ? Other.new : nil
    def nothing = nil
  end
RUBY
row = lambda do |name, body, expression = "Q.new.get", outside = "", target = nil|
  text = "#{ITEM}#{outside}\nclass Q\n  def item(there = true) = Shelf.new.item(there)\n#{body.gsub(/^(?=.)/, "  ")}\nend\n"
  [name, ENV["WITHOUT"] ? { "probe.rb" => text } : { "probe.rb" => text, "sig/nil.rbs" => SIG }, expression, *target]
end
CASES = [
  # The rule's own form: these have to have a type.
  row.("plain", "def get = item.tell"),
  row.("plain, a local", "def get\n  x = item\n  x.tell\nend"),
  row.("chain", "def get = item.list.first"),
  row.("in a list", "def get = [item.tell]"),
  row.("a block", "def get = item.each_one { |n| n }"),
  row.("three classes", "def get(one = true)\n  x = one ? item : Shelf.new.either(true)\n  x.tell\nend", "Q.new.get(false)"),
  # A name an app sets on the left: the value of `x.a = 5` is 5.
  row.("a setter's value", "def get = (item.tell = 5)"),
  row.("a setter, last", "def get\n  item.tell = \"a\"\nend"),
  row.("a setter, or", "def get = (item.tell ||= 5)"),
  row.("a setter, two", "def get\n  item.tell, x = 5, 6\nend"),
  row.("a safe setter", "def get = (item(false)&.tell = 5)"),
  # The call does not end the method.
  row.("rescue", "def get(ok = false)\n  item(ok).tell\nrescue NoMethodError\n  \"a\"\nend"),
  row.("rescue modifier", "def get(ok = false) = (item(ok).tell rescue \"a\")"),
  row.("a local ahead of a rescue", "def get(ok = false)\n  y = \"a\"\n  begin\n    y = item(ok).tell\n  rescue NoMethodError\n  end\n  y\nend"),
  row.("a local ahead, ensure", "def get(ok = false)\n  y = \"a\"\n  begin\n    y = item(ok).tell\n  ensure\n    return y\n  end\nend"),
  row.("ensure returns", "def get(ok = false)\n  item(ok).tell\nensure\n  return \"a\"\nend"),
  row.("rescue, retry", "def get(ok = false)\n  y = item(ok).tell\n  y\nrescue NoMethodError\n  ok = :b\n  retry\nend"),
  row.("rescue in a block", "def swallow\n  yield\nrescue NoMethodError\n  \"a\"\nend\ndef get = swallow { item(false).tell }"),
  row.("a local, a block that swallows", "def swallow\n  yield\nrescue NoMethodError\n  \"a\"\nend\ndef get\n  y = \"a\"\n  swallow { y = item(false).tell }\n  y\nend"),
  row.("a thread", "def get = Thread.new { Thread.current.report_on_exception = false; item(false).tell }.join(0.01) rescue :a"),
  row.("rescue, else", "def get(ok = true)\n  item(ok).tell\nrescue NoMethodError\n  \"a\"\nelse\n  :b\nend"),
  row.("an ivar ahead of a rescue", "def get(ok = false)\n  @y = \"a\"\n  begin\n    @y = item(ok).tell\n  rescue NoMethodError\n  end\n  @y\nend"),
  # nil alone: what the checker takes for nil holds something else.
  row.("nil by a block", "def get\n  x = nil\n  [Item.new].each { |one| x = one }\n  x.tell\nend"),
  row.("nil by a block, other", "def get\n  x = item(false)\n  [Other.new].each { |one| x = one }\n  x.tell\nend"),
  row.("nil in an if", "def get(flag = true)\n  x = nil\n  [Item.new].each { |one| x = one }\n  if flag\n    x.tell\n    \"a\"\n  else\n    1\n  end\nend"),
  row.("nil in an if, to an ivar", "def get(flag = true)\n  x = nil\n  [Item.new].each { |one| x = one }\n  @kept = if flag\n    x.tell\n    \"a\"\n  else\n    1\n  end\n  true\nend\ndef kept = @kept", "Q.new.tap(&:get).kept", "", "Q#kept"),
  row.("nil in an if, to a parameter", "def get(flag = true)\n  x = nil\n  [Item.new].each { |one| x = one }\n  y = if flag\n    x.tell\n    \"a\"\n  else\n    1\n  end\n  keep(y)\nend\nprivate def keep(one) = @one = one", "Q.new.tap(&:get).instance_variable_get(:@one)", "", "Q@one"),
  row.("nil in an if, a block", "def get(flag = true)\n  x = nil\n  [Item.new].each { |one| x = one }\n  [1].map do\n    if flag\n      x.tell\n      \"a\"\n    else\n      1\n    end\n  end\nend"),
  row.("a narrowed reader", "attr_accessor :kept\ndef fill = self.kept = Item.new\ndef get\n  unless kept\n    fill\n    kept.tell\n    return \"a\"\n  end\n  1\nend"),
  row.("a narrowed ivar", "def fill = @kept = Item.new\ndef get\n  unless @kept\n    fill\n    @kept.tell\n    return \"a\"\n  end\n  1\nend"),
  row.("a list of nil", "def get\n  x = [nil]\n  x[0] = Item.new\n  x.map(&:tell)\nend"),
  row.("a list of nil, a block", "def get\n  x = [nil]\n  x[0] = Item.new\n  x.map { |one| one.tell }\nend"),
  row.("a list of nil, joined", "def get(flag = false)\n  x = [nil]\n  x[0] = Other.new\n  flag ? [1] : x.map(&:tell)\nend"),
  row.("a list of nil, first", "def get(flag = false)\n  x = [nil]\n  x[0] = Other.new\n  flag ? 1 : x.first.tell\nend"),
  row.("a list of nil, each", "def get(flag = false)\n  x = [nil]\n  x[0] = Other.new\n  y = 1\n  x.each { |one| y = one.tell }\n  y\nend"),
  row.("nothing, or", "def get(flag = false) = flag ? 1 : (Shelf.new.nothing.tell rescue \"a\")"),
  row.("a hash of nil", "def get(flag = false)\n  x = { a: nil }\n  x[:a] = Other.new\n  flag ? 1 : x[:a].tell\nend"),
  row.("a key that is nil", "def get(flag = false)\n  x = { a: nil }\n  x.store(:a, Other.new)\n  flag ? 1 : x.fetch(:a).tell\nend"),
  row.("a constant of nil", "KEPT = [nil]\ndef get(flag = false)\n  KEPT[0] = Other.new\n  flag ? 1 : KEPT.first.tell\nend"),
  row.("a default nil", "def get(x = nil, flag = false) = flag ? 1 : x.tell", "Q.new.get(Other.new)"),
  # A union with an arm that has no type.
  row.("an untyped arm", "def get(flag = false)\n  x = flag ? item : Loose.new\n  x.tell\nend", "Q.new.get", "class Loose\n  def tell = ENV.instance_eval { :b }\nend\n"),
  row.("an untyped arm, nil too", "def get(way = 2)\n  x = [item, nil, Loose.new][way]\n  x.tell\nend", "Q.new.get", "class Loose\n  def tell = ENV.instance_eval { :b }\nend\n"),
  row.("a class below", "def get(way = 1)\n  x = [item, Below.new][way]\n  x.tell\nend", "Q.new.get", "class Below < Item\n  def tell = :below\nend\n"),
  # The other ways to call the name.
  row.("by a symbol", "def get = [item, item].map(&:tell)"),
  row.("by a safe call", "def get = item(false)&.tell"),
  row.("by a safe call, chained", "def get = item(false)&.word&.size"),
  row.("then", "def get = item.then { |x| x.tell }"),
  row.("tap", "def get = item(false).tap { |x| x&.tell }"),
  row.("in a string", "def get = \"\#{item.tell}\""),
  row.("and, or", "def get = item(false) && item.tell"),
  row.("or", "def get = item(false) || item.tell"),
  row.("a test", "def get = item(false) ? item.tell : \"a\""),
  row.("unless", "def get\n  x = item(false)\n  return \"a\" unless x\n  x.tell\nend"),
  row.("break", "def get = [1].each { break item.tell }"),
  row.("next", "def get = [1].map { next \"a\" if item(false).nil?\n item.tell }"),
  row.("while", "def get\n  x = item(false)\n  y = \"a\"\n  while x\n    y = x.tell\n    x = nil\n  end\n  y\nend"),
  row.("throw", "def get = catch(:a) { throw(:a, \"b\") unless item(false)\n item.tell }"),
  row.("super", "def get = super.tell", "R.new.get", "", "R#get").then { |one| [one[0], one[1].merge("probe.rb" => "#{one[1]["probe.rb"]}class R < Q\n  def get = super\nend\n".sub("def get = super.tell", "def get = item")), *one[2..]] },
  row.("yield's value", "def call_it = yield\ndef get = call_it { item }.tell"),
  row.("a block's answer", "def get = item.each_one { |n| \"a\" }"),
  row.("a block's number", "def get\n  x = []\n  item.each_one { |n| x << n }\n  x\nend"),
  # Names Ruby calls itself.
  row.("to_ary", "def get\n  a, b = pair(false)\n  a\nend\ndef pair(ok) = ok ? Pair.new : nil\ndef use = pair(true).to_ary", "Q.new.get", "class Pair\n  def to_ary = [1, 2]\nend\n"),
  row.("to_ary, nil in a branch", "def get(flag = true)\n  a, b = pair(false)\n  flag ? a : 1\nend\ndef pair(ok) = ok ? Pair.new : nil\ndef use = pair(true).to_ary", "Q.new.get", "class Pair\n  def to_ary = [1, 2]\nend\n"),
  row.("to_ary, a block", "def get\n  y = \"a\"\n  [nil].each { |a, b| y = a }\n  y\nend"),
  row.("to_proc", "def get\n  run = way(false)\n  [3].map(&run)\nend\ndef way(ok) = ok ? Way.new : nil", "Q.new.get.class.to_s && 1", "class Way\n  def to_proc = ->(x) { x.to_s }\nend\n"),
  row.("to_proc, given", "def go(&run) = run ? run.call(1) : \"a\"\ndef get = go(&way(false))\ndef way(ok) = ok ? Way.new : nil", "Q.new.get", "class Way\n  def to_proc = ->(x) { 5 }\nend\n"),
  # Something puts the name on nil after all.
  row.("Object", "def get(flag = true) = item(false).tell", "Q.new.get", "class Object\n  def tell = \"nil\"\nend\n"),
  row.("a module", "def get(flag = true) = item(false).tell", "Q.new.get", "module Tells\n  def tell = \"nil\"\nend\nObject.include(Tells)\n"),
  row.("singleton", "def get = item(false).tell", "Q.new.get", "def nil.tell = \"nil\"\n"),
  row.("a refinement", "def get = item(false).tell", "Q.new.get", "module Tells\n  refine(NilClass) { def tell = \"nil\" }\nend\nusing Tells\n")
].freeze
