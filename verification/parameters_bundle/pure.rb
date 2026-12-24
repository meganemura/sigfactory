# Asks the pure rules alone: which bodies ask a parameter for a method, and
# which take any value, beside what Ruby does with an object that lacks it.
# ruby -I<checkout>/lib pure.rb
require "sigfactory"
N = Sigfactory::Needs
class Late < StandardError; end
class Blank0; end
apart = ->(name) { %w[Late].include?(name) }
puts "a rescue (asked; and whether an object with no title goes through in Ruby)"
[
  "x.title\nrescue Late\nnil",
  "x.title\nrescue Late\n1\nensure\nreturn 2",
  "begin\n  x.title\nrescue Late\n  1\nensure\n  return 2\nend\nx.pages",
  "begin\n  x.title\nrescue Late\n  1\nend\nrescue NoMethodError\n2",
  "[1].each do\n  x.title\nrescue Late\n  1\nensure\n  break\nend\n1",
  "begin\n  x.title\nrescue Late\n  retry\nend",
  "while true\n  begin\n    x.title\n  rescue Late\n    1\n  ensure\n    break\n  end\nend",
  "(x.title rescue 1)\nrescue Late\nnil",
  "x.title\nrescue Late => x\nx.pages",
  "x.title\nrescue (x = \"a\"; Late)\nx.upcase",
  "x.title until true\nrescue Late\nnil",
  "x.title if other\nrescue Late\nnil",
  "x = x.title\nrescue Late\nx.pages",
  "x.title\nelse\n2" 
].each do |body|
  text = "class Q\n  def m(x, other = nil)\n#{body}\n  end\nend\n"
  next puts("  syntax #{body.inspect}") unless Prism.parse(text).success?

  asked = N.new({ "q.rb" => text }, ->(_, _) { [] }, apart: apart).of("::Q#m", 0).fetch(:value).keys
  through = begin
    Module.new.module_eval("#{text}\nQ").new.m(Blank0.new)
    true
  rescue NoMethodError
    false
  end
  puts format("  %-6s %-22s %s", asked.empty? || !through ? "ok" : "WRONG", asked.inspect, body.inspect)
end
puts "top (takes any value; and what Ruby does with an Object, a String, nil)"
A = Sigfactory::AnyValue
H = "  def stop = raise(\"no\")\n  def good?(y) = y.is_a?(String)\n  def ok(y) = y\n"
[
  "raise(\"no\") unless good?(x)\n1",
  "good?(x) || raise(\"no\")",
  "raise \"no\" unless ok(x).is_a?(String)\n1",
  "return 1 if String === x\nstop",
  "return 1 if x.is_a?(String)\nstop",
  "x.is_a?(String) ? 1 : stop",
  "kind = x.class\nraise \"no\" unless kind == String\n1",
  "raise \"no\" unless [x].grep(String).any?\n1",
  "raise \"no\" if [x].compact.empty?\n1",
  "raise \"no\" unless { x => 1 }.key?(\"a\")\n1",
  "raise \"no\" unless x.to_s == x\n1",
  "raise \"no\" unless x.inspect.start_with?(\"\\\"\")\n1",
  "raise \"no\" unless x.eql?(x.to_s)\n1",
  "raise \"no\" unless \"\#{x.class}\" == \"String\"\n1",
  "@kind = x.is_a?(String)\nraise(\"no\") unless @kind\n1",
  "[x].each { |y| raise(\"no\") unless y.is_a?(String) }\n1",
  "[x].each { raise(\"no\") unless _1.is_a?(String) }\n1",
  "raise \"no\" unless x.respond_to?(:upcase)\n1",
  "loop { break if x.is_a?(String); raise \"no\" }\n1",
  "raise \"no\" unless x.to_s.length == 1\n1",
  "raise \"no\" unless x.hash == \"a\".hash\n1",
  "raise \"no\" unless [\"a\", \"b\"].any? { |y| y == x }\n1",
  "raise \"no\" unless \"a\".eql?(x)\n1",
  "want = \"a\"\nraise \"no\" unless want == x\n1",
  "raise \"no\" unless \"a\".casecmp?(\"a\") && @names.to_a.none?(x)\n1"
].each do |body|
  text = "class Q\n  def m(x)\n#{body}\n  end\n#{H}end\n"
  reached = { stop: ["::Q#stop"], good?: ["::Q#good?"], ok: ["::Q#ok"] }
  targets = ->(_, call) { reached.fetch(call.name, []) }
  needs = N.new({ "q.rb" => text }, targets)
  any = A.new(needs.methods, targets, everyone: ->(_) { true }, equals: ->(_, _) { true }).takes?("::Q#m", 0)
  klass = Module.new.module_eval("#{text}\nQ")
  real = [Object.new, "a", nil, 5].map { |v| (klass.new.m(v); "ok") rescue "raise" }
  puts format("  %-5s %-28s %s", any && real.uniq == %w[raise ok].reverse || !any ? "" : (real[0] == "raise" && real[1] == "ok" ? "WRONG" : ""), "#{any} #{real.join(",")}", body.inspect)
end
puts "a hash (looks; and what Ruby gives for an object with no title)"
[
  "def RATES.default(key = nil) = key.title", "RATES.define_singleton_method(:default) { |key = nil| key.title }", "module Odd\n def default(key = nil) = key.title\nend\nRATES.extend(Odd)",
  "class Hash\n def default(key = nil) = key.title\nend", "RATES.send(:\"default_\#{:proc}=\", proc { |_, k| k.title })", "RATES.compare_by_identity"
].each do |rest|
  text = "class Q\n  RATES = { \"a\" => 1 }\n  #{rest}\n  def m(x) = RATES[x]\nend\n"
  node = Prism.parse("RATES[x]").value.statements.body.first
  definitions = Sigfactory::Redefined.definitions({ "q.rb" => text })
  puts format("  %-6s %s", Sigfactory::PlainHashes.new({ "q.rb" => text }, ->(name) { definitions.any? { |d| Sigfactory::ClosedWorld.gives?(d, name.to_s) } }).reads?(node), rest.inspect)
end
