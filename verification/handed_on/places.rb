# frozen_string_literal: true

# Ways a method hands a parameter on unchanged, for the rule that gives the
# parameter the type its callee declares there. For each way this asks the
# checker what it wants at the place, as the rule does (the parameter typed
# with a class that nothing accepts), then gives the parameter that type,
# and compares, for each of a list of values, whether the checker refuses the
# method for it with whether it refuses the same call written out.
#
#   CHECKER=scarp|steep ruby places.rb FOLDER     in sigfactory's bundle
#
# "narrower" means that a value goes to the callee and not to the method,
# "wider" the other way round, and "inside" that the body gets a new line.
require "fileutils"
require "open3"

CALLEES = <<~RBS
  class Marker
  end
  type word = ::String | ::Symbol
  class Item
  end
  class Client
    def plain: (::String scope) -> void
    def key: (scope: ::String) -> void
    def key_or: (?scope: ::String?) -> void
    def both: (::String first, ::Integer second) -> void
    def twice: (::String first, ::Symbol second) -> void
    def rest: (*::String rest) -> void
    def words: (**::String words) -> void
    def options: (::Hash[::Symbol, ::String] options) -> void
    def record: ({ scope: ::String }) -> void
    def list: (::Array[::String] rows) -> void
    def over: (::String scope) -> ::String | (::Symbol scope) -> ::Symbol
    def over_same: (::String scope) -> void | (::Symbol scope) -> void
    def over_count: (::String scope) -> void | (::Symbol scope, ::Integer more) -> void
    def alias_type: (word scope) -> void
    def either: (:asc | :desc | "asc" | nil scope) -> void
    def any: (untyped scope) -> void
    def thing: (::Object scope) -> void
    def text_like: (::string scope) -> void
    def same: (self scope) -> void
    def keep: [T] (T scope) -> T
    def keep_text: [T < ::String] (T scope) -> T
    def tuple: ([::String, ::Integer] scope) -> void
    def work: (^() -> ::String scope) -> void
    def kind: (singleton(::Item) scope) -> void
    def bool: (bool scope) -> void
    def number: (::Integer scope) -> void
    def numeric: (::Numeric scope) -> void
    def scope=: (::String scope) -> ::String
    def []=: (::Symbol key, ::String scope) -> ::String
    def <<: (::String scope) -> self
    def ==: (untyped other) -> bool
    def fetch: [T] (::Symbol key, T scope) -> (::Integer | T)
    def with_block: (::String scope) { (::String) -> void } -> void
    def maybe: () -> ::Client?
    def other: () -> (::Client | ::Server)
    def loose: () -> untyped
  end
  class Server
    def plain: (::Integer scope) -> void
    def both: (::String first, ::Integer second) -> void
  end
  class Narrow < Client
    def plain: (::String | ::Symbol scope) -> void
  end
RBS

# Name => the body, with `x` for the parameter and `c` for a Client.
WAYS = {
  "a place" => "c.plain(x)", "a key" => "c.key(scope: x)", "an optional key" => "c.key_or(scope: x)", "a key in braces" => "c.key(**{ scope: x })", "a splat" => "c.plain(*[x])",
  "two places, one type" => "c.plain(x)\n    c.key(scope: x)", "two places, two types" => "c.plain(x)\n    c.number(x)", "both of one call" => "c.both(x, x)", "both of one call, turned" => "c.twice(x, x)",
  "a rest" => "c.rest(x)", "a rest, twice" => "c.rest(x, x)", "a rest of keys" => "c.words(a: x)", "a hash" => "c.options(scope: x)", "a hash in braces" => "c.options({ scope: x })", "a record" => "c.record({ scope: x })", "a list" => "c.list([x])", "the list" => "c.list(x)",
  "overloads" => "c.over(x)", "overloads, one result" => "c.over_same(x)", "overloads by count" => "c.over_count(x)", "an alias" => "c.alias_type(x)", "literals" => "c.either(x)",
  "untyped" => "c.any(x)", "untyped, then a place" => "c.any(x)\n    c.plain(x)", "Object" => "c.thing(x)", "a text like" => "c.text_like(x)", "self" => "c.same(x)",
  "generic" => "c.keep(x)", "generic, then a place" => "y = c.keep(x)\n    c.plain(x)\n    y.size", "generic, bounded" => "c.keep_text(x)", "generic default" => "y = c.fetch(:a, x)\n    c.plain(x)\n    y.size",
  "Array(), then a place" => "y = Array(x)\n    c.plain(x)\n    y.first.size", "push, then a place" => "y = [1]\n    y.push(x)\n    c.plain(x)",
  "a tuple" => "c.tuple([x, 1])", "a proc" => "c.work(x)", "in a lambda" => "c.work(-> { x })", "a class" => "c.kind(x)", "a bool" => "c.bool(x)", "a number" => "c.number(x)", "a numeric" => "c.numeric(x)",
  "a writer" => "c.scope = x", "an index" => "c[:a] = x", "an operator" => "c << x", "an equal" => "c == x", "a block beside" => "c.with_block(x) { 1 }",
  "a safe call" => "c.maybe&.plain(x)", "a receiver of two" => "c.other.plain(x)", "a receiver of two, one type" => "c.other.both(x, 1)", "a receiver unknown" => "c.loose.plain(x)", "a receiver unknown, then a place" => "c.loose.plain(x)\n    c.plain(x)",
  "in a block" => "c.tap { |each| each.plain(x) }", "in a block, shadowed" => "c.tap { |x| x.plain(\"a\") }\n    c.plain(x)", "two ways" => "c.maybe ? c.plain(x) : c.key(scope: x)", "two ways, two types" => "c.maybe ? c.plain(x) : c.number(x)", "two ways, wider" => "c.maybe ? c.plain(x) : c.over(x)",
  "a narrower receiver" => "Narrow.new.plain(x)", "an argument that is wrong too" => "c.both(x, \"a\")", "a missing argument" => "c.both(x)", "a missing method" => "c.nothing(x)",
}.freeze

VALUES = { "a text" => '"a"', "a symbol" => ":asc", "another symbol" => ":b", "nil" => "nil", "a number" => "1", "a float" => "1.5", "true" => "true", "a list" => '["a"]', "a list of numbers" => "[1]", "an empty list" => "[]", "an empty hash" => "{}",
           "a tuple" => '["a", 1]', "a proc" => '-> { "a" }', "a class" => "Item", "a client" => "Client.new", "a text or nil" => '["a"].first', "a text or a symbol" => '(rand > 0.5 ? "a" : :b)', "a text of literals" => '(rand > 0.5 ? "asc" : :desc)', "an object" => "Object.new", "untyped" => "Client.new.loose" }.freeze

root = File.expand_path(ARGV.fetch(0))
checker = ENV.fetch("CHECKER", "scarp")
FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "sig")])
File.write(File.join(root, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
File.write(File.join(root, "sig/callees.rbs"), CALLEES)

# Each way is a class W0, W1, ... whose file holds the method and, from the
# second round, a call of it and of the text itself for each value.
check = lambda do |types, called|
  FileUtils.rm_f(Dir[File.join(root, "lib/*.rb")] + Dir[File.join(root, "sig/w*.rbs")])
  WAYS.each_with_index do |(_, body), at|
    next unless types.key?(at)

    calls = called ? VALUES.values.each_with_index.map { |value, i| "  def m#{i} = go(Client.new, #{value})\n" } : []
    File.write(File.join(root, "lib/w#{at}.rb"), "class W#{at}\n  def go(c, x)\n    #{body}\n    nil\n  end\n#{calls.join}end\n")
    File.write(File.join(root, "sig/w#{at}.rbs"), "class W#{at}\n  def go: (::Client c, #{types[at]} x) -> void\n#{calls.each_index.map { "  def m#{_1}: () -> void\n" }.join}end\n")
    next unless called

    lines = VALUES.values.each_with_index.map { |value, i| "  def n#{i}(c)\n    x = #{value}\n    #{body}\n    nil\n  end\n" }
    direct = VALUES.values.each_with_index.map { |value, i| "  def n#{i}(c)\n    #{body.gsub(/(?<![\w|.])x(?!\w)/, value)}\n    nil\n  end\n" }
    lines = direct unless body.match?(/\|x\|/)
    File.write(File.join(root, "lib/d#{at}.rb"), "class D#{at}\n#{lines.join}end\n")
    File.write(File.join(root, "sig/wd#{at}.rbs"), "class D#{at}\n#{lines.each_index.map { "  def n#{_1}: (::Client c) -> void\n" }.join}end\n")
  end
  command = checker == "steep" ? %w[steep check --jobs=2 --severity-level=error] : %w[scarp check --with-fixes --severity-level=error]
  out, = Open3.capture2e("bundle", "exec", *command, chdir: root)
  out.scan(/^(lib\/[wd]\d+\.rb):(\d+):(\d+): \[\w+\] (.*(?:\n│ .*)*)/).group_by(&:first)
end

asked = check.call(WAYS.each_with_index.to_h { |_, at| [at, "::Marker"] }, false)
wanted = WAYS.each_with_index.to_h do |_, at|
  said = asked.fetch("lib/w#{at}.rb", []).map { _1[3] }
  [at, said.map { |text| text[/\ACannot pass a value of type `::Marker` as an argument of type `(.*?)`$/, 1] || "? #{text.lines.first.strip}" }]
end
allowed = /\A\(?(?:(?:::[A-Z]\w*)+(?:\[.*\])?|nil|:\w+|"[^"]*"|\d+|true|false| \| )+\)?\??\z/
types = wanted.filter_map { |at, all| [at, all.first] if all.uniq.one? && all.first.match?(allowed) && !all.first.match?(/Marker|untyped/) }.to_h
after = check.call(types, true)
WAYS.each_with_index do |(name, _), at|
  type = types[at]
  unless type
    puts format("%-34s %s", name, "no type: #{wanted[at].uniq.first(2).join(" / ")[0, 120]}")
    next
  end
  lines = File.read(File.join(root, "lib/w#{at}.rb")).lines
  mine = after.fetch("lib/w#{at}.rb", []).map { |_, line, _, text| [lines[line.to_i - 1][/def m(\d+)/, 1]&.to_i, text] }
  own = File.read(File.join(root, "lib/d#{at}.rb")).lines
  direct = after.fetch("lib/d#{at}.rb", []).map { |_, line, _, text| [own[0...line.to_i].reverse.find { _1.match?(/def n/) }[/def n(\d+)/, 1].to_i, text] }
  inside = mine.select { _1.first.nil? }.map(&:last)
  narrower = mine.filter_map(&:first).uniq - direct.map(&:first)
  wider = direct.map(&:first).uniq - mine.filter_map(&:first)
  say = [("narrower: #{narrower.map { VALUES.keys[_1] }.join(", ")}" if narrower.any?), ("wider: #{wider.map { VALUES.keys[_1] }.join(", ")}" if wider.any?), ("inside: #{inside.first.lines.first.strip}" if inside.any?)].compact
  puts format("%-34s %-28s %s", name, type, say.empty? ? "same" : say.join("; "))
end
