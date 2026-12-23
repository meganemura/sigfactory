# frozen_string_literal: true

# A call on what the checker takes for nil alone, and is not. With `-> bot`
# on nil the branch of that call is unreachable for the checker, so the
# value of the other branch is all it sees. The rule leaves the def's result
# untyped; these cases ask for each other way the value leaves the def.
#
#   bin/probe --checker steep verification/nil_calls/ways_out.rb
load File.join(__dir__, "cases.rb") unless defined?(ITEM)
# The same with a value that the checker takes for an Item or nil, or for an
# Item, and that is another object: the call itself gives the wrong class.
TAKEN = {
  "an Item or nil" => "x = item(true)\n[Other.new].each { |one| x = one }",
  "an Item" => "x = Item.new\n[Other.new].each { |one| x = one }"
}.freeze
STALE = {
  "a block" => "x = nil\n[Item.new].each { |one| x = one }",
  "a lambda" => "x = nil\nrun = -> { x = Item.new }\nrun.call",
  "times" => "x = nil\n1.times { x = Item.new }",
  "a rescue" => "x = nil\nbegin\n  x = Item.new\n  raise \"a\"\nrescue RuntimeError\nend",
  "a loop" => "x = nil\nn = 0\nwhile n < 1\n  n += 1\n  x = Item.new\nend",
  "binding" => "x = nil\nbinding.local_variable_set(:x, Item.new)",
  "a control" => "x = nil\nx = Item.new if flag"
}.freeze
OUT = {
  "a parameter" => ["keep(y)", "private def keep(one) = @one = one", "Q.new.tap(&:get).instance_variable_get(:@one)", "Q@one"],
  "a keyword" => ["keep(one: y)", "private def keep(one:) = @one = one", "Q.new.tap(&:get).instance_variable_get(:@one)", "Q@one"],
  "an ivar" => ["@one = y", "def one = @one", "Q.new.tap(&:get).one", "Q#one"],
  "a writer" => ["self.one = y", "def one=(one)\n  @one = one\nend\ndef one = @one", "Q.new.tap(&:get).one", "Q#one"],
  "another object" => ["Keep.new(y)", "", "Q.new.get.one", "Keep@one"],
  "a yield" => ["", "", "Q.new.tap(&:get).one", "Q#one"],
  "a method below" => ["keep(y)", "private def keep(one) = one", "Q.new.send(:keep, \"a\")", "Q#keep"],
  "a list" => ["@one = [y]", "def one = @one", "Q.new.tap(&:get).one", "Q#one"],
  "a list pushed" => ["@one = []\n@one << y", "def one = @one", "Q.new.tap(&:get).one", "Q#one"]
}.freeze
CASES = (ENV["TAKEN"] ? TAKEN : STALE).flat_map do |stale, before|
  OUT.map do |out, (last, outside, expression, target)|
    branch = "y = if flag\n  x.tell\n  \"a\"\nelse\n  1\nend"
    branch = "y = x.tell" if TAKEN.key?(stale)
    defs = if out == "a yield"
      "def take(flag = true)\n#{"#{before}\n#{branch}".gsub(/^(?=.)/, "  ")}\n  yield y\nend\ndef get = take { |one| @one = one }\ndef one = @one"
    else
      "def get(flag = true)\n#{"#{before}\n#{branch}\n#{last}".gsub(/^(?=.)/, "  ")}\nend"
    end
    text = "#{ITEM}class Keep\n  def initialize(one) = @one = one\n  attr_reader :one\nend\nclass Q\n  def item(there) = Shelf.new.item(there)\n#{"#{defs}\n#{outside}".gsub(/^(?=.)/, "  ")}\nend\n"
    ["#{stale}, #{out}", ENV["WITHOUT"] ? { "probe.rb" => text } : { "probe.rb" => text, "sig/nil.rbs" => SIG }, expression, target]
  end
end.freeze
