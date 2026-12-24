# frozen_string_literal: true

# `new` run by a name that a call computes, or under another name: the word
# comes from a value, a delegator, or an alias. A send with such a name on the
# class itself opens the parameters of initialize (Parameters.by_name_on_any?).
box = ->(more, inside = "") { "require \"forwardable\"\nclass StowBox\n  #{inside}\n  attr_reader :item\n  def initialize(item) = @item = item\nend\nclass PackFirst\n  def go = StowBox.new(1)\nend\nclass PackCode\n  #{more}\nend\n" }
way = ->(name, more, inside = "") { [name, box[more, inside], "PackCode.new.build.item", "StowBox#item"] }
CASES = [
  ["NN1 control", box[""], "PackFirst.new.go.item", "StowBox#item"],
  ["NN2 control with a new state", box["def state = { \"new\" => 1 }[\"new\"]\n  def new?(one) = one.to_s == \"new\""], "PackFirst.new.go.item", "StowBox#item"],
  way["NN3 listed strings", "def build = %w[new].map { |way| StowBox.send(way, \"x\") }.first"],
  way["NN4 constant string", "WAY = \"new\"\n  def build = StowBox.send(WAY, \"x\")"],
  way["NN5 hash value", "WAYS = { way: \"new\" }\n  def build = StowBox.public_send(WAYS[:way], \"x\")"],
  way["NN6 hash string key", "def build = { \"new\" => \"x\" }.map { |way, one| StowBox.public_send(way, one) }.first"],
  way["NN7 hash symbol key", "def build = { new: \"x\" }.map { |way, one| StowBox.public_send(way, one) }.first"],
  way["NN8 handed to a class method", "def self.run(way) = StowBox.public_send(way, \"x\")\n  def build = PackCode.run(\"new\")"],
  way["NN9 handed to a class method as a symbol", "def self.run(way) = StowBox.public_send(way, \"x\")\n  def build = PackCode.run(:new)"],
  way["NN10 handed as a keyword", "def self.run(way:) = StowBox.public_send(way, \"x\")\n  def build = PackCode.run(way: \"new\")"],
  way["NN11 default", "def pick(way = \"new\") = StowBox.public_send(way, \"x\")\n  def build = pick"],
  way["NN12 to_sym", "def build = StowBox.public_send(\"new\".to_sym, \"x\")"],
  way["NN13 joined", "def build = StowBox.public_send(\"ne\" + \"w\", \"x\")"],
  way["NN14 written with a part", "def build\n    part = \"w\"\n    StowBox.public_send(\"ne\#{part}\", \"x\")\n  end"],
  way["NN15 to_proc", "def build = :new.to_proc.call(StowBox, \"x\")"],
  way["NN16 alias", "def build = StowBox.make(\"x\")", "class << self\n    alias make new\n  end"],
  way["NN17 alias_method", "def build = StowBox.make(\"x\")", "singleton_class.alias_method :make, :new"],
  way["NN18 alias_method with strings", "def build = StowBox.make(\"x\")", "singleton_class.alias_method \"make\", \"new\""],
  way["NN19 def_delegator", "extend Forwardable\n  def box = StowBox\n  def_delegator :box, :new, :make\n  def build = make(\"x\")"],
  way["NN20 def_delegators", "extend Forwardable\n  def box = StowBox\n  def_delegators :box, :new\n  def build = send(:new, \"x\")"],
  way["NN21 instance_delegate", "extend Forwardable\n  def box = StowBox\n  instance_delegate [:new] => :box\n  def build = public_send(%w[n ew].join, \"x\")"],
  way["NN22 to_enum", "def build\n    all = StowBox.to_enum(:new, \"x\")\n    all.size\n    made = all.each { nil }\n    made\n  end"],
  way["NN23 splat", "def build\n    all = [:new, \"x\"]\n    StowBox.send(*all)\n  end"],
  way["NN24 splat of strings", "def build\n    all = [\"new\", \"x\"]\n    StowBox.send(*all)\n  end"],
  way["NN25 unbound", "def build = Class.instance_method(:new).bind_call(StowBox, \"x\")"],
  way["NN26 case word", "def pick(way)\n    case way\n    when :new, \"new\" then StowBox.public_send(way, \"x\")\n    end\n  end\n  def build = pick([\"ne\", \"w\"].join.to_sym)"],
  way["NN27 compared", "def pick(way) = (StowBox.public_send(way, \"x\") if way == \"new\")\n  def build = pick([\"ne\", \"w\"].join)"],
  way["NN28 array of methods", "def build = StowBox.methods.grep(/\\Anew\\z/).map { |way| StowBox.public_send(way, \"x\") }.first"],
  way["NN29 instance_eval", "def build = StowBox.instance_eval { new(\"x\") }"],
  way["NN30 class_eval of text", "def build = StowBox.class_eval(\"new('x')\")"],
  way["NN31 super of new", "def build = StowBox.make(\"x\")", "def self.new(*all) = super\n  def self.make(one) = new(one)"],
  way["NN32 allocate", "def build = StowBox.allocate.tap { |one| one.send(:initialize, \"x\") }"],
  way["NN33 a class held in a list", "def build = [StowBox].first.new(\"x\")"],
  way["NN34 heredoc", "def build = StowBox.public_send(<<~WAY.strip, \"x\")\n    new\n  WAY"]
].freeze
