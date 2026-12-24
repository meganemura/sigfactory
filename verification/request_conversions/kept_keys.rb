# frozen_string_literal: true

# Lines that give a key of a hash back beside a write that keeps one. Ruby runs each first with a key
# that says when something else than `hash` and `eql?` is called on it (`told`), then PlainHashes
# says whether the write keeps its key. Run from a checkout of the branch:
# `bundle exec ruby -Ilib kept_keys.rb`.
require "sigfactory"

KEY = <<~RUBY
  class Key
    def name = $told = true
  end
RUBY
LINES = {
  "nothing" => "1",
  "keys" => "@rates.keys.each(&:name)",
  "a safe call" => "@rates&.keys.each(&:name)",
  "for" => "for key, _ in @rates do key.name end",
  "a splat" => "[*@rates].each { |key, _| key.name }",
  "a double splat" => "take(**@rates)",
  "a pattern" => "case @rates\n  in Hash => all then all.each_key(&:name)\n  end",
  "a pattern on the right" => "@rates => all\n  all.each_key(&:name)",
  "any? of a matcher" => "@rates.any?(->(pair) { pair.first.name })",
  "count of a matcher" => "@rates.count(Class.new { def ==(pair) = pair.first.name }.new)",
  "include? of an enumerator" => "@rates.each_key.map(&:name)",
  "a loop with next" => "(all = @rates.each).next.first.name",
  "an alias" => "alias_it",
  "a multiple write" => "all, _ = @rates, 1\n  all.each_key(&:name)",
  "clear" => "@rates.clear.each_key(&:name)",
  "each with a block" => "@rates.each { |key, _| key.name }",
  "each with a numbered block" => "@rates.each { _1.first.name }",
  "each with it" => "@rates.each { it.first.name }",
  "each_value of what each gives" => "@rates.each_value { }.each_key(&:name)",
  "an if" => "(@rates if true).each_key(&:name)",
  "an or" => "(@rates || {}).each_key(&:name)",
  "an and" => "(true && @rates).each_key(&:name)",
  "a begin" => "begin\n    @rates\n  end.each_key(&:name)",
  "parentheses" => "(@rates).each_key(&:name)",
  "a write" => "(@rates = @rates).each_key(&:name)",
  "a write that may be" => "(@rates ||= {}).each_key(&:name)",
  "a default of an argument" => "later",
  "a string" => "\"\#{@rates.keys.first.name}\"",
  "delete with a block" => "@rates.delete(1) { @rates.keys.first.name }",
  "fetch with a block" => "@rates.fetch(1) { |one| one.succ }",
  "instance_variable_get" => "instance_variable_get(:@rates).each_key(&:name)",
  "a computed name" => "instance_variable_get(\"@\#{%w[ra tes].join}\").each_key(&:name)",
  "every variable" => "instance_variables.map { instance_variable_get(_1) }.first.each_key(&:name)",
  "a reader" => "rates_of(self).each_key(&:name)",
  "a string of code" => "eval(\"@rates\").each_key(&:name)",
  "a rescue" => "(raise rescue @rates).each_key(&:name)",
  "a while" => "while @rates.any? do @rates.shift.first.name end",
  "a list" => "[@rates].first.each_key(&:name)",
  "an index with a block's value" => "@rates.each_pair { |pair| pair.first.name }",
  "sum" => "@rates.sum { |key, _| key.name; 1 }",
  "store" => "@rates.store(1, @rates).each_key(&:name)",
  "a value that is the hash" => "@rates[1] = @rates\n  @rates[1].each_key { _1.name if Key === _1 }",
  "values with the pair" => "@rates[1] = @rates.assoc(@key)\n  @rates[1].first.name"
}.freeze
OTHERS = {
  "attr_reader" => ["attr_reader :rates", "Cart.new.tap { |one| one.rate(Key.new) }.rates.each_key(&:name)"],
  "attr_accessor" => ["attr_accessor :rates", "Cart.new.tap { |one| one.rate(Key.new) }.rates.each_key(&:name)"],
  "a def" => ["def rates = @rates", "Cart.new.tap { |one| one.rate(Key.new) }.rates.each_key(&:name)"],
  "a class above" => ["", "class Big < Cart\n  def all = @rates.each_key(&:name)\nend\nBig.new.tap { |one| one.rate(Key.new) }.all"],
  "a module" => ["include Told", "Cart.new.tap { |one| one.rate(Key.new) }.all", "module Told\n  def all = @rates.each_key(&:name)\nend"],
  "instance_exec" => ["", "Cart.new.tap { |one| one.rate(Key.new) }.instance_exec { @rates.each_key(&:name) }"],
  "read from outside" => ["", "Cart.new.tap { |one| one.rate(Key.new) }.instance_variable_get(:@rates).each_key(&:name)"],
  "read by a list of names" => ["", "one = Cart.new.tap { |each| each.rate(Key.new) }\none.instance_variables.each { |name| one.instance_variable_get(name).each_key(&:name) }"],
  "as an object's values" => ["", "require \"active_support/all\"\nCart.new.tap { |one| one.rate(Key.new) }.instance_values.fetch(\"rates\").each_key(&:name)"],
  "def_delegators" => ["extend Forwardable\n  def_delegators :@rates, :each_key", "Cart.new.tap { |one| one.rate(Key.new) }.each_key(&:name)", "require \"forwardable\""],
  "delegate" => ["delegate :each_key, to: :@rates", "Cart.new.tap { |one| one.rate(Key.new) }.each_key(&:name)", "require \"active_support/all\""],
  "opened again" => ["", "class Cart\n  def all = @rates.keys.each(&:name)\nend\nCart.new.tap { |one| one.rate(Key.new) }.all"],
  "a constant of the class" => ["", "Same = Cart\nclass Same\n  def all = @rates.keys.each(&:name)\nend\nCart.new.tap { |one| one.rate(Key.new) }.all"]
}.freeze

def cart(line, more = "") = "class Cart\n  def initialize = @rates = {}\n  def rate(key) = (@key = key; @rates[key] ||= 1; nil)\n  #{more}\n  def take(**all) = all.each_key(&:name)\n  def rates_of(one) = one.instance_eval { @rates }\n  def later(all = @rates) = all.each_key(&:name)\n  def alias_it = (list = [] << @rates; list.first.each_key(&:name))\n  def told\n  #{line}\n  end\nend\n"

def keeps?(texts)
  hashes = Sigfactory::PlainHashes.new(texts, ->(_) { false }, listed: ->(_) { false }, held: lambda do
    named, any, inside = Sigfactory::Workspace.variable_sets(texts)
    Set.new([*named.keys, *inside.keys.filter_map(&:last)]) unless any || inside.any? { |(_, name), _| name.nil? }
  end)
  queue = texts.values.map { Prism.parse(_1).value }
  while (node = queue.pop)
    return hashes.keeps?(node) if node.is_a?(Prism::IndexOrWriteNode)

    queue.concat(node.compact_child_nodes)
  end
end

def say(name, texts, run)
  code = "$told = false\n#{KEY}#{texts.values.join("\n")}\n#{run}\nprint($told ? \"told\" : \"kept\")"
  ran = IO.popen(["ruby", "-W0", "-e", code], err: %i[child out], &:read).lines.last.to_s[0, 70]
  kept = keeps?(texts.merge("run.rb" => run))
  puts "#{ran.end_with?("told") && kept ? "WRONG" : "right"}  #{ran}, #{kept ? "keeps" : "goes on"}  #{name}"
end

LINES.each do |name, line|
  helped = { "a double splat" => 1, "a default of an argument" => 1, "a reader" => 1, "an alias" => 1 }.key?(name)
  text = cart(line)
  text = text.lines.reject { _1.match?(/def (?:take|rates_of|later|alias_it)\b/) }.join unless helped
  say(name, { "cart.rb" => text }, "Cart.new.tap { |one| one.rate(Key.new) }.told")
end
OTHERS.each do |name, (more, run, ahead)|
  text = cart("1", more).lines.reject { _1.match?(/def (?:take|rates_of|later|alias_it)\b/) }.join
  say(name, { "ahead.rb" => ahead.to_s, "cart.rb" => text }, run)
end
