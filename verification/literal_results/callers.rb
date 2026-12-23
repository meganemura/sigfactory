# frozen_string_literal: true

# Callers of a method whose every exit is a literal. Every caller runs in Ruby
# (one whose pattern does not match is passed over) and is checked twice: with
# the method written as the class (`Symbol`) and as the union of its literals
# (`:asc | :desc`). A line is printed when, with the union alone,
#
#   refused   the checker reports something, though the caller runs
#   wrong     the type of the caller's value does not hold what Ruby gives
#   lost      a planted mistake (`nme`) on that value is not found
#
#   CHECKERS="scarp steep" ruby callers.rb FOLDER [GROUP]     in sigfactory's bundle
require "fileutils"
require "open3"
require "rbs"
require "rbs/test"

SYMBOL = {
  # The value itself.
  "itself" => "dir", "to_s" => "dir.to_s", "to_sym" => "dir.to_sym", "upcase" => "dir.upcase", "succ" => "dir.succ", "dup" => "dir.dup", "clone" => "dir.clone", "then" => "dir.then { _1 }",
  "tap" => "dir.tap { 1 }", "itself, called" => "dir.itself", "freeze" => "dir.freeze", "in a text" => "\"\#{dir} x\"", "in a symbol" => ":\"\#{dir}_x\"", "to_proc" => "dir.to_proc", "clamp" => "dir.clamp(:a, :b)",
  # Tests.
  "== of one" => "dir == :asc", "== of none" => "dir == :other", "!= of none" => "dir != :other", "== then a value" => "dir == :other ? 1 : \"ab\"", "case of all" => "case dir\nwhen :asc then 1\nwhen :desc then \"ab\"\nend",
  "case of all, else" => "case dir\nwhen :asc then 1\nwhen :desc then 2\nelse \"ab\"\nend", "case of all, else raises" => "case dir\nwhen :asc then 1\nwhen :desc then 2\nelse raise \"no\"\nend", "case of one, else" => "case dir\nwhen :asc then 1\nelse \"ab\"\nend",
  "case of one, nil" => "case dir\nwhen :desc then 1\nend", "case of none" => "case dir\nwhen :other then 1\nelse \"ab\"\nend", "case of a list" => "case dir\nwhen *%i[asc other] then 1\nelse \"ab\"\nend", "case of two" => "case dir\nwhen :asc, :other then 1\nelse \"ab\"\nend",
  "in of all" => "case dir\nin :asc then 1\nin :desc then 2\nend", "in of one, else" => "case dir\nin :asc then 1\nelse \"ab\"\nend", "in Symbol" => "case dir\nin Symbol => one then one\nend", "=> one" => "dir => one\none",
  "a test" => "dir ? 1 : \"ab\"", "nil?" => "dir.nil? ? 1 : \"ab\"", "is_a?" => "dir.is_a?(Symbol) ? 1 : \"ab\"", "is_a? of another" => "dir.is_a?(String) ? 1 : \"ab\"", "||" => "dir || :other", "&&" => "dir && 1", "not" => "!dir", "unless" => "1 unless dir == :other",
  "a local tested by case, then kept in a list" => "d = dir\ncase d\nwhen :asc\n  all = [d]\n  all << :other\n  all.last\nend", "a local tested by ==, then kept in a list" => "d = dir\nif d == :asc\n  all = [d]\n  all << :other\n  all.last\nend",
  "a local tested by case, then kept in a hash" => "d = dir\ncase d\nwhen :asc\n  all = { a: d }\n  all[:b] = :other\n  all[:b]\nend", "a local tested by in, then kept in a list" => "d = dir\ncase d\nin :asc\n  all = [d]\n  all << :other\n  all.last\nelse 1\nend",
  "case, a list, then" => "all = case dir when :asc then [dir] else [:x] end\nall << :other\nall.last",
  # A local that is written again.
  "a local, written again" => "d = dir\nd = :other\nd", "a local, ||=" => "d = dir\nd ||= :other\nd", "a local, by if" => "d = dir\nd = :other if d == :asc\nd", "a local, by a guard" => "d = dir\nd = :other unless d == :desc\nd",
  "a local, in a block" => "d = dir\n[1].each { d = :other }\nd", "a local, in a block, by a call" => "d = dir\n[:b].each { |one| d = one }\nd", "a local, in a while" => "d = dir\nd = :other while d != :other\nd", "a local, in an until" => "d = dir\nuntil d == :other\n  d = :other\nend\nd",
  "a local, in a for" => "d = dir\nfor d in [:other] do end\nd", "a local, in a rescue" => "d = dir\nbegin\n  raise \"x\"\nrescue StandardError\n  d = :other\nend\nd", "a local, in an ensure" => "d = dir\nbegin\n  1\nensure\n  d = :other\nend\nd", "a local, in a lambda" => "d = dir\n-> { d = :other }.call\nd",
  "a local, by a multiple write" => "d = dir\nd, e = :other, 1\nd", "a local, first nil" => "d = nil\nd = dir\nd = :other if d\nd", "a local, first another" => "d = :first\n[1].each { d = dir }\nd", "a local, in a loop with a test" => "d = dir\n3.times { d = d == :asc ? :mid : :top }\nd",
  "a local, in a begin while" => "d = dir\nbegin\n  d = d == :other ? :done : :other\nend while d != :done\nd", "a local, tested in a block" => "d = dir\n[1].each { d = :other if d == :asc }\nd == :other ? 1 : \"ab\"",
  # A parameter or an instance variable that takes it.
  "a parameter" => "given(dir)", "a parameter with a default" => "given_or(dir)", "a parameter, kept in a list" => "given(dir).then { |one| [one] << :other }.last", "an instance variable" => "@d = dir\n@d", "an instance variable, written again" => "@d = dir\n@d = :other\n@d",
  "a keyword" => "keyed(by: dir)", "a block's parameter" => "yields(dir) { |one| one }", "a block's value" => "handed { dir }", "a block's value, or another" => "handed { flag ? :other : dir }",
  # In another value.
  "in a list" => "[dir]", "a list, <<" => "all = [dir]\nall << :other\nall.last", "a list of two" => "all = [dir, :x]\nall << :other\nall.last", "a list, +" => "([dir] + [:other]).last", "a list, include?" => "[dir].include?(:other)", "a list, splat" => "[*[dir], :other].last",
  "a hash's value" => "{ a: dir }[:a]", "a hash, []=" => "h = { a: dir }\nh[:b] = :other\nh[:b]", "a hash, merge" => "{ a: dir }.merge(b: :other)[:b]", "a hash's key" => "h = { dir => 1 }\nh[:other] = 2\nh[:other]", "a hash, default" => "h = Hash.new(dir)\nh[:a] = :other\nh[:a]",
  "map" => "all = [1].map { dir }\nall << :other\nall.last", "map, then" => "[1].map { dir }.push(:other).last", "to_h" => "h = [1].to_h { [_1, dir] }\nh[2] = :other\nh[2]", "group_by" => "h = [1].group_by { dir }\nh[:other] = [2]\nh[:other]", "zip" => "[1].zip([dir])", "inject" => "[:b].inject(dir) { |_, one| one }",
  "inject, no first" => "[dir, :b].inject { |_, one| one }", "each_with_object" => "[1].each_with_object([dir]) { |_, all| all << :other }.last", "a Set" => "Set.new([dir]).add(:other).size", "Array.new" => "all = Array.new(1) { dir }\nall << :other\nall.last", "Array()" => "all = Array(dir)\nall << :other\nall.last",
  "a list from a test" => "all = dir == :asc ? [dir] : []\nall << :other\nall.last", "an enumerator" => "Enumerator.new { |out| out << dir << :other }.to_a.last", "sort_by" => "[1].sort_by { dir }", "partition" => "[dir].partition { _1 == :other }.last", "min_by" => "[1].min_by { dir }", "sum" => "[1].sum { dir == :asc ? 1 : 2 }",
  "tally" => "h = [dir].tally\nh[:other] = 1\nh[:other]", "a list compared" => "[dir] == [:other]", "a list, minus" => "([dir] - [:other]).last", "a list, |" => "([dir] | [:other]).last", "fetch with a default" => "[dir].fetch(3, :other)", "fetch with a block" => "[dir].fetch(3) { :other }", "dig" => "{ a: { b: dir } }.dig(:a, :b)",
  "a list, index" => "[:asc, :desc].index(dir)", "a list, delete" => "all = %i[asc desc]\nall.delete(dir)\nall.last", "a hash, by it" => "{ asc: 1, desc: 2 }[dir]", "a hash, fetch" => "{ asc: 1, desc: 2 }.fetch(dir)", "a hash, fetch, another" => "{ asc: 1 }.fetch(dir, \"ab\")", "a hash, key?" => "{ asc: 1 }.key?(dir)",
  "a constant of names" => "NAMES.include?(dir)", "a constant's place" => "NAMES[dir == :asc ? 0 : 1]", "a constant hash" => "KINDS[dir]", "send" => "[2, 1].public_send(dir == :asc ? :min : :max)", "a Struct" => "s = Struct.new(:d).new(dir)\ns.d = :other\ns.d", "catch" => "catch(dir) { throw dir, 1 }",
  "a pair" => "one, two = dir, 1\none", "a pair, swapped" => "one, two = dir, :other\none, two = two, one\none", "a return in a block" => "[1].each { return dir }\n:other", "loop break" => "loop { break dir }", "a proc" => "-> { dir }.call", "a proc of two" => "work = -> { dir }\nwork = -> { :other }\nwork.call", "a lambda, its default" => "->(one = dir) { one }.call(:other)",
  "a memo" => "@kept ||= dir\n@kept", "<=>" => "dir <=> :other", "=~" => "dir =~ /a/", "[]" => "dir[0]", "size" => "dir.size", "hash" => "dir.hash == :asc.hash", "instance_of?" => "dir.instance_of?(Symbol)", "respond_to?" => "dir.respond_to?(:upcase)", "frozen?" => "dir.frozen?", "send of it" => "\"ab\".respond_to?(dir)"
}.freeze
INTEGER = {
  "itself" => "wide", "+" => "wide + 1", "a counter" => "n = wide\nn += 1\nn", "a counter in a block" => "n = wide\n[1].each { n += 1 }\nn", "a counter in a while" => "n = wide\nn -= 1 while n > 3\nn", "a counter in times" => "n = wide\n3.times { |i| n = i }\nn", "a counter in an until" => "n = wide\nuntil n.zero?\n  n -= 1\nend\nn",
  "a counter that turns a float" => "n = wide\n[1].each { n *= 1.5 }\nn", "times" => "wide.times.to_a.last", "times, itself" => "wide.times { 1 }", "upto" => "wide.upto(30).to_a.last", "upto, itself" => "wide.upto(30) { 1 }", "a place" => "%w[a b c][wide]", "first" => "[1, 2].first(wide)", "a sum" => "[1].sum { wide }", "a sum with a first" => "[1].sum(wide)", "inject" => "[1].inject(wide) { |a, b| a + b }",
  "inject by a name" => "[wide, 1].inject(:+)", "a max" => "[wide, 5].max", "clamp" => "wide.clamp(1, 5)", "clamp of itself" => "3.clamp(wide, 30)", "abs" => "wide.abs", "-@" => "-wide", "+@" => "+wide", "~" => "~wide", "to_i" => "wide.to_i", "floor" => "wide.floor(-1)", "ceil" => "wide.ceil(-2)", "round" => "wide.round(-1)", "truncate" => "wide.truncate(-1)", "succ" => "wide.succ", "divmod" => "wide.divmod(3)",
  "coerce" => "wide.coerce(2.5)", "**" => "wide ** 2", "** below" => "wide ** -1", "/" => "wide / 3", "fdiv" => "wide.fdiv(3)", "digits" => "wide.digits", "a range" => "(1..wide).to_a.last", "a range, step" => "(1..wide).step(3).to_a", "a range, sum" => "(1..wide).sum", "a step" => "wide.step(30, 5).to_a", "a step, itself" => "wide.step(30, 5) { 1 }", "rand" => "rand(wide).class", "a comparison" => "wide > 5 ? 1 : \"ab\"", "zero?" => "wide.zero? ? 1 : \"ab\"",
  "== of none" => "wide == 7 ? 1 : \"ab\"", "== of a float" => "wide == 10.0 ? 1 : \"ab\"", "case of a range" => "case wide\nwhen 0..15 then 1\nelse \"ab\"\nend", "case of a float" => "case wide\nwhen 10.0 then 1\nelse \"ab\"\nend", "case of all" => "case wide\nwhen 10 then 1\nwhen 20 then \"ab\"\nend", "a list, times" => "[1] * wide", "a list, <<" => "all = [wide]\nall << 7\nall.last", "a hash, a count" => "h = { a: wide }\nh[:a] += 1\nh[:a]",
  "a hash, a default" => "h = Hash.new(wide)\nh[:a] += 1\nh[:a]", "an instance variable's count" => "@n = wide\n@n += 1\n@n", "a parameter that counts" => "counted(wide)", "a text" => "format(\"%d\", wide)", "ljust" => "\"a\".ljust(wide).size", "Integer()" => "Integer(wide)", "Float()" => "Float(wide)", "dup" => "wide.dup", "chr" => "wide.chr", "[] of bits" => "wide[0]", "a gcd" => "wide.gcd(4)", "between?" => "wide.between?(1, 5)", "a sort" => "[wide, 1].sort.first", "a minmax" => "[wide, 1].minmax"
}.freeze
STRING = {
  "itself" => "mode", "dup, then <<" => "s = mode.dup\ns << \"x\"\ns", "+@, then <<" => "s = +mode\ns << \"x\"\ns", "clone, unfrozen, then <<" => "s = mode.clone(freeze: false)\ns << \"x\"\ns", "dup, upcase!" => "s = mode.dup\ns.upcase!\ns", "dup, replace" => "s = mode.dup\ns.replace(\"b\")\ns", "dup, []=" => "s = mode.dup\ns[0] = \"b\"\ns", "dup, clear" => "s = mode.dup\ns.clear\ns",
  "dup, tested" => "s = mode.dup\ns << \"x\"\ncase s\nwhen \"asc\" then 1\nwhen \"desc\" then 2\nelse \"ab\"\nend", "-@" => "-mode", "itself, called" => "mode.itself", "dup" => "mode.dup", "String()" => "String(mode)", "String.new" => "s = String.new(mode)\ns << \"x\"\ns", "to_s" => "mode.to_s", "to_str" => "mode.to_str", "b" => "s = mode.b\ns << \"x\"\ns", "encode" => "s = mode.encode(\"UTF-8\")\ns << \"x\"\ns", "scrub" => "s = mode.scrub\ns << \"x\"\ns", "unicode_normalize" => "mode.unicode_normalize", "strip" => "mode.strip", "+" => "mode + \"x\"", "*" => "mode * 2",
  "a counter of text" => "s = mode\n[1].each { s += \"x\" }\ns", "a text, +=" => "s = mode\ns += \"x\"\ns", "a text" => "\"\#{mode}\"", "a text, then <<" => "s = \"\#{mode}\"\ns << \"x\"\ns", "== of none" => "mode == \"other\" ? 1 : \"ab\"", "case of all" => "case mode\nwhen \"asc\" then 1\nwhen \"desc\" then 2\nend", "case of a pattern" => "case mode\nwhen /a/ then 1\nelse \"ab\"\nend", "to_sym" => "mode.to_sym", "a list, <<" => "all = [mode]\nall << \"x\"\nall.last", "each_char" => "mode.each_char { 1 }", "each_line" => "mode.each_line { 1 }",
  "a join" => "[mode, \"x\"].join(\"-\")", "a sum" => "[\"x\"].sum(mode) { _1 }", "inject" => "[\"x\"].inject(mode) { |a, b| a + b }", "sub" => "mode.sub(\"a\", \"b\")", "tr" => "mode.tr(\"a\", \"b\")", "presence" => "mode.empty? ? nil : mode", "force_encoding of a dup" => "mode.dup.force_encoding(\"UTF-8\") << \"x\"", "dup.concat" => "mode.dup.concat(\"x\")", "then dup" => "mode.then(&:dup) << \"x\"", "map dup" => "[mode].map(&:dup).each { _1 << \"x\" }.last", "a parameter, dup" => "given(mode).dup << \"x\""
}.freeze
OR_NIL = SYMBOL.slice("itself", "to_s", "case of all", "case of all, else", "||", "a test", "nil?", "a local, ||=", "a list, <<").merge(
  "a safe call" => "dir&.to_s", "tested" => "d = dir\nd.upcase if d", "case with nil" => "case dir\nwhen :asc then 1\nwhen :desc then 2\nwhen nil then 3\nend"
).freeze
GROUPS = {
  "symbol" => ["flag ? :asc : :desc", "Symbol", ":asc | :desc", SYMBOL], "the other symbol" => ["flag ? :desc : :asc", "Symbol", ":asc | :desc", SYMBOL],
  "or nil" => ["flag ? :asc : (flag.nil? ? :desc : nil)", "Symbol?", "(:asc | :desc)?", OR_NIL],
  "integer" => ["flag ? 10 : 20", "Integer", "10 | 20", INTEGER], "the other integer" => ["flag ? 20 : 10", "Integer", "10 | 20", INTEGER],
  "string" => ["flag ? \"asc\" : \"desc\"", "String", "\"asc\" | \"desc\"", STRING], "the other string" => ["flag ? \"desc\" : \"asc\"", "String", "\"asc\" | \"desc\"", STRING]
}.freeze
picked = GROUPS.select { |name, _| ARGV[1].nil? || name.start_with?(ARGV[1]) }
HELPERS = <<~B
  NAMES = %i[asc desc].freeze
  KINDS = { asc: 1, desc: 2 }.freeze
  def flag = @flag
  def given(one) = one
  def given_or(one = :name) = one
  def keyed(by:) = by
  def yields(one) = yield(one)
  def handed = yield
  def counted(one)
    [1].each { one = one.succ }
    one
  end
B
SIGS = "  NAMES: Array[Symbol]\n  KINDS: Hash[Symbol, Integer]\n  @flag: bool\n  def flag: () -> bool\n"
indent = ->(text, by) { text.gsub(/^(?=.)/, " " * by) }
code = lambda do |plant|
  picked.each_value.with_index.map do |(body, _, _, callers), g|
    calls = callers.each_value.with_index.map { |text, i| plant ? "  def go_#{i}\n    x = begin\n#{indent.(text, 6)}\n    end\n    x.nme_#{i}\n  end\n" : "  def go_#{i}\n#{indent.(text, 4)}\n  end\n" }.join
    "class Desk#{g}\n#{indent.(HELPERS, 2)}  def initialize = @flag = true\n  def dir = #{body}\n  alias wide dir\n  alias mode dir\n#{calls}end\n"
  end.join
end
signatures = lambda do |narrow|
  picked.each_value.with_index.map do |(_, wide, union, callers), g|
    type = narrow ? "(#{union})" : wide
    "class Desk#{g}\n#{SIGS}  @d: #{type}\n  @n: #{type}\n  @kept: #{type}\n  def dir: () -> #{type}\n  def wide: () -> #{type}\n  def mode: () -> #{type}\n  def given: (#{type} one) -> #{type}\n  def given_or: (?(#{type} | Symbol) one) -> (#{type} | Symbol)\n  def keyed: (by: #{type}) -> #{type}\n" \
      "  def yields: [T] (#{type}) { (#{type}) -> T } -> T\n  def handed: [T] () { () -> T } -> T\n  def counted: (#{type} one) -> untyped\n#{callers.size.times.map { "  def go_#{_1}: () -> untyped\n" }.join}end\n"
  end.join
end

root = File.expand_path(ARGV.fetch(0))
%w[lib sig].each { FileUtils.mkdir_p(File.join(root, _1)) }
File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\"; configure_code_diagnostics(Steep::Diagnostic::Ruby.default) }\n")
eval("# frozen_string_literal: true\n#{code.(false)}") # rubocop:disable Security/Eval
values = {}
picked.each_value.with_index do |(_, _, _, callers), g|
  desk = Object.const_get("Desk#{g}")
  callers.size.times do |i|
    values[[g, i]] = desk.new.public_send("go_#{i}")
  rescue NoMatchingPatternError
    nil
  end
end
builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
holds = lambda do |type, value|
  RBS::Test::TypeCheck.new(self_class: Object, builder:, sample_size: nil, unchecked_classes: [], instance_class: Object, class_class: Class).value(value, RBS::Parser.parse_type(type, require_eof: true))
rescue StandardError => e
  "cannot tell (#{e.message[0, 60]})"
end

ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  said = [false, true].product([false, true]).to_h do |narrow, plant|
    text = "# frozen_string_literal: true\n#{code.(plant)}"
    File.write(File.join(root, "lib/desk.rb"), text)
    File.write(File.join(root, "sig/desk.rbs"), signatures.(narrow))
    place = [nil, nil]
    places = text.lines.map do |line|
      place = [$1.to_i, nil] if line =~ /^class Desk(\d+)/
      place = [place.first, $1.to_i] if line =~ /def go_(\d+)$/
      place
    end
    output, = Open3.capture2e("bundle", "exec", checker, "check", "--severity-level=hint", chdir: root)
    abort output[0, 3000] if output !~ /problem|No type error/i || output =~ %r{sig/desk\.rbs:}
    [[narrow, plant], output.scan(%r{lib/desk\.rb:(\d+):\d+: \[(\w+)\] (.*)}).map { |line, level, words| [places[line.to_i - 1], "[#{level}] #{words}"] }]
  end
  counts = Hash.new(0)
  puts "#{checker}: #{values.size} callers"
  picked.each_with_index do |(group, (_, _, _, callers)), g|
    callers.keys.each_with_index do |name, i|
      next unless values.key?([g, i])

      value = values[[g, i]]
      mine = ->(narrow, plant) { said[[narrow, plant]].select { _1.first == [g, i] }.map(&:last) }
      (mine[true, false] - mine[false, false]).each { |words| counts["refused, #{words[/\w+/]}"] += 1; puts "  refused   #{group}: #{name}: #{words}" }
      planted, before = [true, false].map { |narrow| mine[narrow, true].find { _1.include?("nme_#{i}`") }&.[](/Type `(.*)` does not have/, 1) }
      if planted.nil?
        counts["untyped"] += 1
        puts "  lost      #{group}: #{name}: #{before} before, for #{value.inspect}" if before
        next
      end
      next counts["the same"] += 1 if before == planted

      right = holds.(planted, value)
      counts[right == true ? "narrower" : "wrong"] += 1
      puts "  #{right == true ? "ok       " : "wrong    "} #{group}: #{name}: #{planted} for #{value.inspect}, #{before} before#{" #{right}" if right.is_a?(String)}" if right != true || ENV["ALL"]
    end
  end
  puts "  #{counts}"
end
