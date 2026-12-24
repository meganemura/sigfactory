# frozen_string_literal: true

# `names.each(&norm)`, where some method of the name gives :define_method, for BlockSymbols. Ruby
# runs each text first: `made` says that the block defined Order#x. Run with
# `ruby -I<checkout>/lib block_values.rb` in the bundle of the checkout.
require "prism"
require "set"
require "sigfactory/redefined"
require "sigfactory/block_symbols"


base = ->(rest, name = "Deep") { "class Order\n  def norm = ->(x) { x }\n  def self.go(on) = on.go\n  def go = [[Order, :x, -> { 1 }]].each { |row| row.inject(nil, &norm) }\nend\n#{rest}\n#{name}.new.go\n" }
TEXTS = {
  "right" => base.("", "Order"),
  "an accessor below" => base.("class Deep < Order\n  attr_accessor :norm\n  def initialize = @norm = :KIND\nend"),
  "an accessor below, written by its writer" => base.("class Deep < Order\n  attr_accessor :norm\n  def initialize = self.norm = :KIND\nend"),
  "a reader below" => base.("class Deep < Order\n  attr_reader :norm\n  def initialize = @norm = :KIND\nend"),
  "attr below" => base.("class Deep < Order\n  attr :norm\n  def initialize = @norm = :KIND\nend"),
  "a delegate below" => base.("require \"active_support/all\"\nclass Deep < Order\n  delegate :norm, to: :other\n  def other = Struct.new(:norm).new(:KIND)\nend"),
  "a delegate of Ruby below" => base.("require \"forwardable\"\nclass Deep < Order\n  extend Forwardable\n  def_delegators :other, :norm\n  def other = Struct.new(:norm).new(:KIND)\nend"),
  "an attribute of the class below" => base.("require \"active_support/all\"\nclass Deep < Order\n  class_attribute :norm, default: :KIND\nend"),
  "an accessor of a module below" => base.("require \"active_support/all\"\nclass Deep < Order\n  cattr_accessor :norm, default: :KIND\nend"),
  "a Struct above another module" => base.("module Lend\n  def self.lend(kind) = kind.prepend(Module.new { attr_reader :norm })\nend\nclass Deep < Order\n  def initialize = @norm = :KIND\nend\nLend.lend(Deep)"),
  "an alias below" => base.("class Deep < Order\n  def other = :KIND\n  alias norm other\nend"),
  "a second name below" => base.("class Deep < Order\n  def other = :KIND\n  alias_method :norm, :other\nend"),
  "a method of a computed name" => base.("class Deep < Order\n  \"norm size\".split.each { |name| define_method(name) { :KIND } }\nend"),
  "a method of an object" => base.("class Deep < Order\n  def initialize = define_singleton_method(\"no\" + \"rm\") { :KIND }\nend"),
  "a missing method" => base.("class Deep < Order\n  undef_method(\"norms\".chomp(\"s\"))\n  def method_missing(*) = :KIND\n  def respond_to_missing?(*) = true\nend"),
  "a def in a string" => base.("class Deep < Order\n  class_eval \"def no\" + \"rm = :KIND\"\nend"),
  "a memo" => "class Order\n  def norm = @norm ||= pick\n  def pick = :KIND\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a return in a block" => "class Order\n  def norm\n    [1].each { |x| return :KIND if x }\n    ->(x) { x }\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a return in an ensure" => "class Order\n  def norm\n    ->(x) { x }\n  ensure\n    return :KIND\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a retry" => "class Order\n  def norm\n    raise \"x\" unless @again\n    found\n  rescue\n    @again = true\n    retry\n  end\n  def found = :KIND\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a raise of the object" => "class Lend\n  define_method(:\"rai\#{}se\") { |*| :KIND }\nend\nclass Order < Lend\n  def norm = raise(\"x\")\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a list that shows each" => "class Order\n  def norm\n    case 1\n    in Integer => held then held && pick\n    end\n  end\n  def pick = :KIND\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a pattern that binds the name" => "class Order\n  def norm\n    case { a: :KIND }\n    in { a: held } then held\n    end\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a block whose self is another object" => "class Other\n  define_method(\"no\" + \"rm\") { :KIND }\nend\nclass Order\n  def norm = ->(x) { x }\n  def go = Other.new.instance_exec { [[Order]].each { |row| row.inject(nil, &norm) } }\nend\nOrder.new.go\n",
  "a block whose self is a Struct" => "class Order\n  def norm = ->(x) { x }\n  def go = Struct.new(*%w[norm]).new(:KIND).instance_exec { [[Order]].each { |row| row.inject(nil, &norm) } }\nend\nOrder.new.go\n",
  "a proc of a method object of the def" => "class Order\n  def norm = method(:pick)\n  def pick(kind, *) = kind.define_method(:x) { 1 }\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a lambda that gives the name back" => "class Order\n  def norm = -> { :KIND }.call\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a parameter with a default" => "class Order\n  def norm(name = :KIND) = name\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a parameter by a send" => "class Order\n  def norm(name) = name\n  def lent(name) = __send__(\"no\" + \"rm\", name)\n  def go = [[Order]].each { |row| row.inject(nil, &lent(:KIND)) }\nend\nOrder.new.go\n",
  "a list of returns" => "class Order\n  def norm\n    return *[:KIND].first\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm.first) }\nend\nOrder.new.go\n",
  "a while" => "class Order\n  def norm\n    while true do break :KIND end\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a local that a loop leaves" => "class Order\n  def norm\n    found = while true do break :KIND end\n    found\n  end\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n",
  "a catch" => "class Order\n  def norm = catch(:a) { throw :a, :KIND }\n  def go = [[Order]].each { |row| row.inject(nil, &norm) }\nend\nOrder.new.go\n"
}.freeze
TEXTS.each do |name, text|
  # `kind.define_method(:x, body)`: the element is the class and what the block is given is the rest.
  code = text.gsub("[[Order]].each { |row| row.inject(nil, &norm) }", "[Order].each_with_index.map { |kind, _| [kind].each(&norm) }").gsub("[[Order, :x, -> { 1 }]].each { |row| row.inject(nil, &norm) }", "[Order].each(&norm)")
             .gsub("[kind].each(&norm)", "[kind].each(&norm)").gsub("&norm.first)", "&norm.first)").gsub(":KIND", ":remove_total")
  code = "class Module\n  def remove_total = define_method(:x) { 1 }\nend\n#{code}"
  ran = IO.popen(["ruby", "-e", "begin\n#{code}\nrescue StandardError, NoMethodError => e\n  $stdout.print(e.class, \" \")\nend\nprint(Order.method_defined?(:x) ? \"made\" : \"none\")"], err: File::NULL, &:read)
  kept = Sigfactory::BlockSymbols.new([["a.rb", Prism.parse(code).value]]) { %w[define_method send remove_total].include?(_1) }.places.size
  puts "#{ran.end_with?("made") && kept.zero? ? "WRONG" : "right"}  #{ran}, #{kept.zero? ? "let go" : "kept"}  #{name}"
end
