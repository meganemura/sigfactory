# frozen_string_literal: true

# Defs that write a local again where a checker does not follow the write,
# put together by chance out of four parts: what the local held first, a
# test around the rest, the write, and the read. Ruby runs each def with two
# flags, and RBS's own run-time check says whether the type that sigfactory
# writes holds what came out.
#
#   SIGFACTORY=<checkout> SEED=1 COUNT=600 bundle exec ruby -W0 mixed.rb FOLDER   # a new folder
#   CHECKER=steep, ONLY=<pattern of a part's name>, SHOW=n, TABLES=or_writes.rb, PART=15 (defs a class)
#
# A part names the local `x`. W stands for the write, R for the read.
require "fileutils"
require "open3"
require "rbs"
require "rbs/test"
require "timeout"

HELP = <<~RUBY
  class Src
    def self.int = "6".to_i
    def self.word = "w".dup
    def self.sym = "s".to_sym
    def self.maybe(flag) = flag ? "m".dup : nil
    def self.kind = String
    def self.pair(one) = [one, 1].map { _1 }
    def self.any(value) = value
    def self.run = yield
    def self.twice = [yield, yield].last
    def self.risky(flag) = flag ? raise(KeyError, "k") : 1.5
  end
RUBY
FIRST = {
  "a number" => "x = Src.int", "a word" => "x = Src.word", "nil" => "x = nil", "a class" => "x = Src.kind", "a word or nil" => "x = Src.maybe(flag)", "untyped" => "x = Src.any(5)",
  "none" => nil, "in a branch" => "x = Src.int if flag", "a number, twice" => "x = Src.int\nx = Src.word if flag", "true" => "x = true", "with a line comment" => "x = Src.int # held", "over lines" => "x = [\n  1,\n  2\n].first",
  "a value with a block" => "x = [1].map do |i|\n  i.to_s\nend.first"
}.freeze
VALUES = { "a number" => "Src.int", "a word" => "Src.word", "nil" => "nil", "a class" => "Src.kind", "a symbol" => "Src.sym", "maybe" => "Src.maybe(flag)" }.freeze
WRITES = {
  "nothing" => "", "a block" => "[1].each { x = V }", "a block over lines" => "[1].each do |i|\n  x = V\nend", "a yield" => "Src.run { x = V }", "a lambda" => "go = -> { x = V }\ngo.call", "a proc" => "go = proc { x = V }\ngo.()",
  "a while" => "i = 0\nwhile i < 2\n  i += 1\n  x = V\nend", "a while with a test" => "i = 0\nwhile (i += 1) < 3\n  x = V\n  break if flag\nend", "an until" => "i = 0\nuntil i == 1\n  i += 1\n  x = V\nend",
  "a do while" => "i = 0\nbegin\n  i += 1\n  x = V\nend while i < 2", "a loop" => "loop do\n  x = V\n  break\nend",
  "a rescue" => "begin\n  x = V\n  Src.risky(flag)\nrescue KeyError\n  nil\nend", "in a rescue" => "begin\n  Src.risky(flag)\nrescue KeyError\n  x = V\nend", "an ensure" => "begin\n  Src.risky(false)\nensure\n  x = V\nend",
  "a rescue modifier" => "(x = V; Src.risky(flag)) rescue nil", "a retry" => "tried = false\nbegin\n  Src.risky(!tried)\nrescue KeyError\n  tried = true\n  x = V\n  retry\nend",
  "an else" => "begin\n  Src.risky(flag)\nrescue KeyError\n  nil\nelse\n  x = V\nend",
  "a pair" => "x, z = Src.pair(V)", "the second of a pair" => "z, x = Src.pair(V)", "a rest" => "z, *x = Src.pair(V)", "a nested pair" => "z, (x, w) = [1, Src.pair(V)]", "a literal pair" => "x, z = V, 1",
  "a text" => "\"\#{x = V}\"", "a symbol text" => ":\"a\#{x = V.to_s}\"", "a pattern" => "case { k: V }\nin { k: x } then nil\nend", "a pattern of a list" => "case [1, V]\nin [z, x] then nil\nend", "a find pattern" => "[1, V] => [*, x]", "an in test" => "{ k: V } in { k: x }",
  "a named pattern" => "V => x", "a pinned as" => "case V\nin Object | nil => x then nil\nend", "a named group" => "/(?<x>w)/ =~ Src.word", "a for" => "for x in [V] do end", "a for of a pair" => "for z, x in [[1, V]] do end", "a for of none" => "for x in Src.word.scan(/q/) do end",
  "a caught" => "begin\n  Src.risky(flag)\nrescue KeyError => x\n  nil\nend", "a caught and more" => "begin\n  Src.risky(flag)\nrescue KeyError => x\n  x = V\nend", "a caught in a block" => "[1].each do\n  Src.risky(flag)\nrescue KeyError => x\n  nil\nend",
  "an or" => "[1].each { x ||= V }", "an and" => "[1].each { x &&= V }", "an op" => "[1].each { x = x.to_s\n x += \"a\" }", "a default" => "->(q = (x = V)) { q }.call", "a block argument" => "[1].each(&(x = V; :to_s))",
  "an argument" => "Src.any(x = V)", "an argument in a block" => "[1].each { Src.any(x = V) }", "a hash" => "{ k: (x = V) }", "a variable" => "@other = (x = V)", "a class variable" => "$held = (x = V)", "a condition" => "nil if (x = V)", "a condition in a block" => "[1].each { nil if (x = V) }",
  "a branch" => "x = V if flag", "a ternary" => "flag ? (x = V) : 1", "a case" => "case flag\nwhen true then x = V\nend", "a case with in" => "case flag\nin true then x = V\nin false then nil\nend",
  "a nested block" => "[1].each { [2].each { x = V } }", "a block of the same name" => "[5].each { |x| x }", "a block that writes its own" => "[5].each { |x| x = V }", "a lambda with its own" => "->(x) { x = V }.call(1)", "a block local" => "[1].each { |i; x| x = V }", "a def" => "def (Object.new).z = (x = V)",
  "later" => "go = -> { x = V }\nSrc.any(x)\ngo.call", "a numbered block" => "[V].each { x = _1 }", "an it block" => "[V].each { x = it }", "a tap" => "Src.any(1).tap { x = V }", "a catch" => "catch(:t) { x = V\n throw :t }",
  "a method's block" => "Src.twice { x = x.nil? ? V : x }", "a range" => "((x = V; 1)..2)", "a not" => "!(x = V)", "a return" => "return x = V if flag", "a safe call" => "nil&.foo(x = V)", "a safe call on it" => "(x = V)&.itself", "an index write" => "h = {}\nh[x = V] = 1", "a heredoc" => "Src.any(<<~T)\n  \#{x = V}\nT"
}.freeze
AROUND = {
  "nothing" => "W\nR", "an if" => "if x\n  W\n  R\nelse\n  x\nend", "an unless" => "unless x\n  W\n  R\nend", "a class test" => "if x.is_a?(K)\n  W\n  R\nend", "a class test, else" => "if x.is_a?(K)\n  :no\nelse\n  W\n  R\nend", "a kind" => "if x.kind_of?(K)\n  W\n  R\nend",
  "an instance_of" => "return R if x.instance_of?(K)\nW\nR", "a triple" => "if K === x\n  W\n  R\nend", "a triple of a word" => "if \"w\" === x\n  W\n  R\nend", "a nil test" => "if x.nil?\n  W\n  R\nelse\n  R\nend", "a nil test, returned" => "return 1 if x.nil?\nW\nR", "a nil compared" => "if x == nil\n  W\n  R\nend", "nil compared to it" => "if nil == x\n  W\n  R\nend",
  "a word compared" => "if x == \"w\"\n  W\n  R\nend", "a number compared" => "if x == 6\n  W\n  R\nend", "a class compared" => "if x == K\n  W\n  R\nend", "a class compared to it" => "if K == x\n  W\n  R\nend", "a class below" => "if x.is_a?(Class) && x <= K\n  W\n  R\nend", "another class" => "if x != K\n  W\n  R\nend",
  "a not" => "if !x\n  W\n  R\nend", "a not of a test" => "if !x.is_a?(K)\n  W\n  R\nend", "a copy tested" => "if (q = x).is_a?(K)\n  W\n  R\nend", "a copy" => "q = x\nif q.is_a?(K)\n  W\n  R\nend", "a copy, both" => "if (q = x)\n  W\n  [q, R]\nend", "a begin tested" => "if begin; x; end.is_a?(K)\n  W\n  R\nend", "parens tested" => "if ((1; x)).is_a?(K)\n  W\n  R\nend",
  "a case" => "case x\nwhen K\n  W\n  R\nelse\n  R\nend", "a case of a word" => "case x\nwhen \"w\", 6\n  W\n  R\nend", "a case of nil" => "case x\nwhen nil\n  W\n  R\nend", "a case of a copy" => "case q = x\nwhen K\n  W\n  R\nend", "a case of an and" => "case true && x\nwhen K\n  W\n  R\nend", "a case of an or" => "case nil || x\nwhen K\n  W\n  R\nend",
  "a case of parens" => "case (1; x)\nwhen K\n  W\n  R\nend", "a case of a pair" => "case (q, w = x, 1)\nwhen K, Array\n  W\n  R\nend", "a case of a begin" => "case begin; x; end\nwhen K\n  W\n  R\nend", "a case of a call" => "case x.itself\nwhen K\n  W\n  R\nend", "a case with no value" => "case\nwhen x.is_a?(K)\n  W\n  R\nend", "a case of a ternary" => "case flag ? x : x\nwhen K\n  W\n  R\nend",
  "a pattern" => "case x\nin K\n  W\n  R\nelse\n  R\nend", "an in" => "if x in K\n  W\n  R\nend", "a pattern in a list" => "case [x]\nin [K]\n  W\n  R\nelse\n  nil\nend", "a pinned" => "case Src.int\nin ^x\n  W\n  R\nelse\n  R\nend",
  "a test in an and" => "if flag && x.is_a?(K)\n  W\n  R\nend", "a test in an or" => "if x.nil? || x.is_a?(K)\n  W\n  R\nend", "an and" => "x.is_a?(K) && begin\n  W\n  R\nend", "an or" => "x.is_a?(K) || begin\n  W\n  R\nend", "a safe call" => "if x&.itself\n  W\n  R\nend", "a safe test" => "if x&.is_a?(K)\n  W\n  R\nend",
  "a respond" => "if x.respond_to?(:upcase)\n  W\n  R\nend", "a kept test" => "ok = x.is_a?(K)\nif ok\n  W\n  R\nend", "a kept and" => "ok = x && x.is_a?(K)\nif ok\n  W\n  R\nend", "a while" => "while x\n  W\n  return R\nend\nR", "an until" => "until x.is_a?(K)\n  W\n  return R\nend\nx", "a loop with a test" => "2.times do\n  return R if x.is_a?(K)\n  W\nend\nR",
  "a while that tests" => "i = 0\nwhile (i += 1) < 3\n  return R if x.is_a?(K)\n  W\nend\nR", "a rescue" => "begin\n  W\n  Src.risky(flag)\nrescue KeyError\n  R\nend", "a rescue of the def's own" => "begin\n  Src.risky(flag)\nrescue KeyError => x\n  W\n  R\nend", "a for" => "for x in [1, 2]\n  W\nend\nR", "a for that returns" => "for x in [1, 2]\n  W\n  return R\nend",
  "a block" => "[1].map do\n  W\n  R\nend.first", "a block, then" => "[1].each { W2 }\nR", "a lambda" => "go = lambda do\n  W\n  R\nend\ngo.call", "a lambda from before" => "go = -> { R }\nW\ngo.call", "a lambda from a clause" => "go = nil\nbegin\n  Src.risky(true)\nrescue KeyError => x\n  go = -> { R }\nend\nW\ngo.call", "a lambda from a for" => "go = nil\nfor x in [1]\n  go = -> { R }\nend\nW\ngo.call",
  "a lambda from a test" => "go = nil\ngo = -> { R } if x.is_a?(K)\nW\ngo&.call", "a lambda, returned from a clause" => "begin\n  Src.risky(true)\nrescue KeyError => x\n  go = -> { R }\n  begin\n    W\n  end\n  return go.call\nend", "an ensure" => "begin\n  W\n  R\nensure\n  Src.int\nend"
}.freeze
READS = {
  "itself" => "x", "in a list" => "[x]", "in a hash" => "{ k: x }", "a copy" => "(y = x; y)", "or" => "(x || :none)", "and" => "(x && :some)", "safe" => "x&.to_s", "a ternary" => "(x ? x : :none)", "a class test" => "(x.is_a?(Integer) ? x : :no)", "an or write" => "(x ||= :late)", "an and write" => "(x &&= :and)",
  "a block" => "[1].map { x }.first", "a lambda" => "-> { x }.call", "a text" => "\"\#{x}\"", "nil?" => "x.nil?", "a call" => "x.itself", "a block's own" => "[7].map { |x| x }.first", "a pair's" => "[[7, :b]].map { |(x, z)| z }.first", "then" => "x.then { |x| x }", "a tuple" => "[x, 1]", "a list of a tuple" => "[[x, 1]].first", "a splat" => "[*x]",
  "through a variable" => "(@vN = x)", "in a list, kept" => "(@vN = [x])", "copied, kept" => "(y = x; @vN = y)", "handed on" => "own(x)", "unless" => "(x unless x.nil?)", "a write of itself" => "(x = x)", "defined" => "defined?(x)", "returned" => "(return x if x; 1)", "yes or no" => "!x", "an equal" => "(x == 6 ? x : :other)", "a case" => "(case x when Integer then x else :e end)"
}.freeze
LAYOUTS = {
  "plain" => "def sN(flag)\nB\nend", "no parentheses" => "def sN flag\nB\nend", "a rescue" => "def sN(flag)\nB\nrescue ZeroDivisionError\n  nil\nend", "an ensure" => "def sN(flag)\nB\nensure\n  Src.int\nend", "both" => "def sN(flag)\nB\nrescue ZeroDivisionError => e\n  e\nelse\n  R\nensure\n  Src.int\nend",
  "commented" => "def sN(flag) # why\nB\nend", "over lines" => "def sN(\n  flag\n)\nB\nend", "a line after" => "def sN(flag)\nB\n\n  # the end\nend", "private" => "public def sN(flag)\nB\nend", "with a block" => "def sN(flag, &run)\nB\nend", "with an option" => "def sN(flag, other = 1, k: 2)\nB\nend", "with x given" => "def sN(flag, x = 5)\nB\nend"
}.freeze
load(File.expand_path(ENV["TABLES"], __dir__)) if ENV["TABLES"]
PART = Integer(ENV.fetch("PART", "150"))
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
chance = Random.new(Integer(ENV.fetch("SEED", "1")))
pick = ->(table) { table.to_a.sample(random: chance) }
rows = []
tries = 0
until rows.size >= Integer(ENV.fetch("COUNT", "600")) || (tries += 1) > 200_000
  layout, first, around, write, value, read = [LAYOUTS, FIRST, AROUND, WRITES, VALUES, READS].map(&pick)
  layout = LAYOUTS.first if chance.rand < 0.5
  names = [layout, first, around, write, value, read].map(&:first)
  next if only && !names.join(" / ").match?(only)

  at = rows.size
  written = write.last.gsub("V") { value.last }
  indent = ->(text, by) { text.lines.map { |line| line.strip.empty? ? line : (" " * by) + line }.join }
  body = [first.last, around.last.gsub(/^( *)W$/) { indent.(written, _1[/\A */].size) }.gsub("W2") { written.include?("\n") ? "x = #{value.last}" : written }.gsub("R") { read.last }.gsub(/\bK\b/, chance.rand < 0.6 ? "Integer" : "String")].compact.join("\n")
  text = layout.last.sub(/^B$/) { indent.(body, 2).gsub(/^ +(T)$/, "\\1") }.gsub(/^  R$/) { "  #{read.last}" }.gsub(/\b([sv])N\b/) { "#{_1[0]}#{at}" }.gsub("@vN", "@v#{at}")
  text = text.gsub("own(x)", "own#{at}(x)")
  next unless Prism.parse_success?(text)

  rows << [names, text]
end
root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root)

FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
File.write(File.join(root, "lib/help.rb"), HELP)
extra = ->(text, at) { [("def g#{at} = @v#{at}" if text.include?("@v#{at}")), ("def own#{at}(value) = value\nprivate :own#{at}" if text.include?("own#{at}("))].compact.map { "\n#{_1}" }.join }
texts = rows.each_with_index.each_slice(PART).with_index.map do |slice, part|
  "class Mixed#{part}\n#{slice.map { |(_, text), at| "#{text}#{extra.(text, at)}\n" }.join("\n").gsub(/^(?=.)(?!T$)/, "  ")}end\n"
end
texts.each_with_index { |text, part| File.write(File.join(root, "lib/mixed#{part}.rb"), text) }
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
%w[init rbs].each do |command|
  out, = Open3.capture2e({ "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", command, chdir: root)
  warn out.lines.last(2).join if command == "rbs"
end
[HELP, *texts].each { eval(_1, TOPLEVEL_BINDING) } # rubocop:disable Security/Eval
builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
check = RBS::Test::TypeCheck.new(self_class: Object, instance_class: Object, class_class: Class, builder: builder, sample_size: 100, unchecked_classes: [])
said = Dir[File.join(root, "sig/sigfactory/**/mixed*.rbs")].reduce({}) { |all, path| all.merge(File.read(path).scan(/def ([sg]\d+): \(.*?\) (?:\??\{ .*? \} )?-> (.*)$/).to_h) }
tally = Hash.new(0)
wrong = []
holds = lambda do |type, held|
  check.value(held, RBS::Parser.parse_type(type))
rescue StandardError
  false
end
judge = lambda do |type, held|
  next type if ["untyped", "none"].include?(type)
  next "raises" if held.empty?

  held.all? { holds.(type, _1) } ? "ok" : "HOLE"
end
File.open(File.join(root, "rows.tsv"), "w") do |file|
  rows.each_with_index do |(names, text), at|
    given = Hash.new { |hash, key| hash[key] = [] }
    [true, false].each do |flag|
      it = Object.const_get("Mixed#{at / PART}").new
      begin
        given["s"] << Timeout.timeout(1) { it.public_send("s#{at}", flag) }
      rescue StandardError, NoMatchingPatternError, LocalJumpError, UncaughtThrowError, Timeout::Error
        nil
      end
      given["g"] << it.public_send("g#{at}") if it.respond_to?("g#{at}")
    end
    given.each do |kind, held|
      type = said["#{kind}#{at}"] || "none"
      verdict = judge.(type, held)
      tally[verdict] += 1
      file.puts [verdict, kind, *names, type, held.map { _1.inspect[0, 40] }.join(" and ")].join("\t")
      wrong << [kind, names, type, held, text] if verdict == "HOLE"
    end
  end
end
wrong.first(Integer(ENV.fetch("SHOW", "5"))).each { |kind, names, type, held, text| puts "HOLE #{kind} #{names.join(" / ")}: #{type} is #{held.map(&:inspect).join(" and ")[0, 80]}\n#{text}\n\n" }
puts "#{rows.size} defs: #{tally.map { |verdict, count| "#{count} #{verdict}" }.join(", ")}"
