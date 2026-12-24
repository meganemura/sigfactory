# frozen_string_literal: true

# `names.each(&norm)`, where a class below defines `norm` by a computed name and gives back the symbol
# of a definer that a text writes only where the rule takes it for no value. Ruby runs each text
# first: `made` says that the block defined Order#x. Run with `ruby -I<checkout>/lib given_back.rb`.
require "sigfactory"

text = ->(back, more = "") { "class Order\n  def norm = ->(x) { x }\n  def go = [Order].each(&norm)\nend\nclass Deep < Order\n#{more}  \"norm size\".split.each { |name| define_method(name) { #{back} } }\nend\nDeep.new.go\n" }
TEXTS = {
  "right, a class with no other norm" => "class Order\n  def norm = ->(x) { x }\n  def go = [Order].each(&norm)\nend\nOrder.new.go\n",
  "a symbol as a value" => text.(":remove_total"),
  "a key of a hash" => text.("{ remove_total: 1 }.keys.first"),
  "a key by its value" => text.("{ remove_total: 1 }.key(1)"),
  "a keyword that a call passes" => text.("held(remove_total: 1)", "  def held(**all) = all.keys.first\n"),
  "a method object's name" => text.("method(:remove_total).name", "  def remove_total = 1\n"),
  "a method object's name, on a class" => text.("Order.method(:remove_total).name"),
  "a string made a symbol" => text.("\"remove_total\".to_sym"),
  "a list of strings" => text.("%w[remove_total].first.to_sym"),
  "the name that a def gives" => text.("made", "  def made = singleton_class.class_eval { def remove_total = 1 }\n"),
  "the name of the def that runs" => text.("remove_total", "  def remove_total = __method__\n"),
  "an error's name" => text.("(begin; nil.remove_total; rescue NoMethodError => e; e.name; end)"),
  "the first word of a send, put in a list" => text.("[self].map { |one| one.public_send(:then) { :remove_total } }.first")
}.freeze
TEXTS.each do |name, body|
  code = "class Module\n  def remove_total = define_method(:x) { 1 }\nend\n#{body}"
  ran = IO.popen(["ruby", "-e", "begin\n#{code}\nrescue StandardError => e\n  $stdout.print(e.class, \" \")\nend\nprint(Order.method_defined?(:x) ? \"made\" : \"none\")"], err: File::NULL, &:read)
  kept = Sigfactory::BlockSymbols.new([["a.rb", Prism.parse(code).value]]) { %w[define_method send remove_total].include?(_1) }.places.size
  puts "#{ran.end_with?("made") && kept.zero? ? "WRONG" : "right"}  #{ran}, #{kept.zero? ? "let go" : "kept"}  #{name}"
end
