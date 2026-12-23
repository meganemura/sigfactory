# frozen_string_literal: true

# What each target of `a, b = value` holds, against the type that sigfactory
# writes for a def that ends with it: each value below in each form of a
# multiple assignment. Ruby says what the target holds, and RBS's own
# run-time check says whether the type holds.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 spread.rb FOLDER    # a new folder
#   CHECKER=steep, ONLY=<pattern of a value or a form>, PART=0/8 (an eighth of the values)
#
# The value's own type, as the checker prints it, stands in each line, since
# the rule asks only about that type.
require "fileutils"
require "open3"
require "rbs"
require "rbs/test"
require "set"

HELP = <<~RUBY
  class Pair < Array
    def to_ary = [:own, :own]
  end
  class Asked
    def to_ary = [1, "a"]
  end
  class Listed
    def to_a = [1, "a"]
  end
  class Src
    def self.ints = "1 2 3".split.map(&:to_i)
    def self.words = "a b".split
    def self.none = "".split
    def self.mixed(flag) = flag ? "1 2".split.map(&:to_i) : nil
    def self.word_or(flag) = flag ? "a b".split : "alone"
    def self.many = "1 2".split.map { [_1, _1.to_i] }
    def self.deep = [[1, [2, "x"]], [3, [4, "y"]]].map { _1 }
    def self.any(value) = value
    def self.pair = Pair.new([1, "a"])
    def self.one_of(flag) = flag ? 5 : :five
    def self.table = { a: 1, b: 2 }
  end
RUBY
VALUES = {
  "a list" => "Src.ints", "an empty list" => "Src.none", "a list or nil, a list" => "Src.mixed(true)", "a list or nil, nil" => "Src.mixed(false)",
  "a list or a text, a list" => "Src.word_or(true)", "a list or a text, a text" => "Src.word_or(false)", "a list of pairs" => "Src.many", "an element of it" => "Src.many.first", "nested" => "Src.deep.first",
  "divmod" => "7.divmod(2)", "partition" => "\"a:b\".partition(\":\")", "halves" => "Src.ints.partition(&:odd?)", "minmax" => "Src.ints.minmax", "minmax of none" => "Src.none.minmax",
  "scan" => "\"ab\".scan(/(a)(b)/).first", "scan without groups" => "\"ab\".scan(/a|b/)", "captures" => "\"ab\".match(/(a)(z)?/).captures", "named" => "\"ab\".match(/(a)(z)?/)&.captures", "values_at" => "Src.ints.values_at(0, 9)",
  "a slice" => "Src.ints.each_slice(2).first", "a zip" => "Src.ints.zip(Src.words).last", "a hash" => "Src.table", "a pair of a hash" => "Src.table.first", "min_by" => "Src.table.min_by { |_, v| v }", "sorted" => "Src.table.sort_by { |_, v| v }.first", "grouped" => "Src.ints.group_by(&:odd?).first", "a hash's list" => "Src.table.to_a",
  "a range" => "(1..3)", "a set" => "Set[1, 2]", "an enumerator" => "Src.ints.each", "a struct" => "Struct.new(:a, :b).new(1, 2)", "a number" => "5", "nil" => "nil", "false" => "false", "a class with to_ary" => "Asked.new", "a class with to_a" => "Listed.new", "a list of its own class" => "Src.pair",
  "one of two" => "Src.one_of(true)", "untyped" => "Src.any(Src.ints)", "a list or false" => "(Src.table[:a] == 2 && Src.ints)", "a list or a number" => "(Src.table[:a] == 1 ? Src.ints : 5)", "a list of lists or nil" => "[Src.words, nil].last", "two kinds of lists" => "(Src.table[:a] == 1 ? Src.ints : Src.words)", "a tuple of two lengths" => "(Src.table[:a] == 1 ? [1, \"a\", :b] : [2, \"b\"])", "a tuple or nil" => "(Src.table[:a] == 1 ? [1, \"a\"] : nil)", "a tuple or a list" => "(Src.table[:a] == 1 ? [:a, \"a\"] : Src.ints)",
  "a tuple in a variable" => ["w = [1, \"a\"]", "w"], "a tuple that grew" => ["w = [1, \"a\"]", "w << :new", "w"], "a tuple turned" => ["w = [1, \"a\"]", "w.reverse!", "w"], "a tuple written" => ["w = [1, \"a\"]", "w[1] = :new", "w"], "a tuple under two names" => ["w = [1, \"a\"]", "o = w", "o.unshift(:new)", "w"], "a tuple a block grew" => ["w = [1, \"a\"]", "[1].each { w.unshift(:new) }", "w"], "a tuple a method grew" => ["w = [1, \"a\"]", "grow(w)", "w"], "a list written" => ["w = Src.ints", "w << 5", "w"], "a list cleared" => ["w = Src.ints", "w.clear", "w"],
  "a list with nil" => "[1, nil, 2].map { _1 }", "a frozen tuple" => "[1, \"a\"].freeze", "a copy" => "[1, \"a\"].dup", "an Array()" => "Array(Src.mixed(false))", "a splat of a tuple" => "[*[1, \"a\"], :b]", "a sum" => "([1] + [\"a\"])", "a take" => "[1, \"a\"].take(1)", "a compact" => "[nil, \"a\"].compact", "a list and more" => "[*Src.ints, \"z\"]", "more and a list" => "[\"z\", *Src.ints]"
}.freeze
FORMS = {
  "a, b" => ["a, b = V", %w[a b]], "a, *b" => ["a, *b = V", %w[a b]], "*a, b" => ["*a, b = V", %w[a b]], "a, *b, c" => ["a, *b, c = V", %w[a b c]], "a," => ["a, = V", %w[a]], "a, *" => ["a, * = V", %w[a]], "*a" => ["*a = V", %w[a]],
  "a, (b, c)" => ["a, (b, c) = V", %w[a b c]], "(a, b), c" => ["(a, b), c = V", %w[a b c]], "a, (*b, c)" => ["a, (*b, c) = V", %w[b c]], "((a,),)" => ["((a, ), ) = V", %w[a]],
  "of a splat" => ["a, b = *V", %w[a b]], "of a splat and one" => ["a, b = *V, 5", %w[a b]], "of one and a splat" => ["a, b, c = :s, *V", %w[a b c]], "a list in brackets" => ["a, b = [V, 5]", %w[a b]],
  "to self" => ["self.held, b = V", %w[self.held b]], "to a variable" => ["a, @kept = V", %w[a @kept]], "to an index" => ["h = {}", "a, h[:k] = V", %w[a h[:k]]], "twice" => ["a, a = V", %w[a]], "of itself" => ["a = V", "a, b = a", %w[a b]],
  "its value" => ["c = (a, b = V)", %w[c a]], "ends with it" => ["a, b = V", ["(a, b = V)"]], "in a condition" => ["c = (a, b = V) ? 1 : nil", %w[c b]], "in a line" => ["a, b = c, d = V", %w[a b c]], "in a line, a pair last" => ["a = b, c = V", %w[a b c]],
  "or nil" => ["a, b = V rescue nil", %w[a b]], "in a rescue" => ["begin", "a, b = V", "raise \"no\" if b.nil?", "rescue RuntimeError", "a = :rescued", "end", %w[a b]], "by a case" => ["a, b = case Src.table[:a] when 1 then V else [:x, :y] end", %w[a b]], "by an if" => ["a, b = if Src.table[:a] == 2 then [:x, :y] else V end", %w[a b]], "by an or" => ["a, b = V || [:x, :y]", %w[a b]], "by a begin" => ["a, b = begin; V; end", %w[a b]],
  "in a branch" => ["a, b = V if Src.table[:a] == 1", %w[a b]], "in a branch not taken" => ["a, b = V if Src.table[:a] == 2", %w[a b]], "in a block" => ["c = [1].map { a, b = V; b }.first", %w[c]], "a parameter" => ["d, e = V", "c = ->(q) { q }.call(e)", %w[c]], "a default" => ["a, b = V", "b ||= :none", %w[a b]], "a test" => ["a, b = V", "c = b ? b : :none", %w[c]], "a test of the first" => ["a, b = V", "c = a.nil? ? :none : b", %w[c]], "a test of the value" => ["return :gone unless (a, b = V)", %w[a b]],
  "for" => ["for a, b in [V] do end", %w[a b]], "taken by a block" => ["c = [V].map { |a, b| b }.first", "d = [V].map { |a, *b| b }.first", %w[c d]], "taken by a deep block" => ["c = [[1, V]].map { |a, (b, d)| d }.first", %w[c]]
}.freeze
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
part, parts = ENV.fetch("PART", "0/1").split("/").map(&:to_i)
mine = VALUES.each_with_index.select { |_, at| at % parts == part }.to_h { _1.first }
rows = mine.flat_map do |value, given|
  FORMS.flat_map do |form, (*lines, targets)|
    next [] if only && !value.match?(only) && !form.match?(only)

    *before, last = given
    targets.map { |target| [value, form, last, [*before, *lines.map { |line| line.gsub("V", last) }, target]] }
  end
end
own = mine.map { |value, (*before, last)| [value, "itself", last || before.first, last ? [*before, last] : before] }
rows = own + rows
body = lambda do |row, at|
  "  def s#{at}\n#{row[3].map { "    #{_1}\n" }.join}  end\n"
end
root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root)

FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
File.write(File.join(root, "lib/help.rb"), HELP)
BASE = "class SpreadN\n  attr_accessor :held\n  def grow(list) = list.unshift(:new)\n"
texts = rows.each_with_index.each_slice(300).with_index.map { |slice, part| [part, "#{BASE.sub("N", part.to_s)}#{slice.map { |row, at| body.(row, at) }.join}end\n"] }
texts.each { |part, text| File.write(File.join(root, "lib/spread#{part}.rb"), text) }
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
%w[init rbs].each do |command|
  out, = Open3.capture2e({ "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", command, chdir: root)
  warn out.lines.last(2).join if command == "rbs"
end
[HELP, *texts.map(&:last)].each { eval(_1, TOPLEVEL_BINDING) } # rubocop:disable Security/Eval
loader = RBS::EnvironmentLoader.new
environment = RBS::Environment.from_loader(loader)
_, directives, declarations = RBS::Parser.parse_signature("class Pair < Array[untyped]\nend\nclass Asked\nend\nclass Listed\nend\n")
buffer = RBS::Buffer.new(name: "help.rbs", content: "")
environment.add_source(RBS::Source::RBS.new(buffer, directives, declarations))
builder = RBS::DefinitionBuilder.new(env: environment.resolve_type_names)
check = RBS::Test::TypeCheck.new(self_class: Object, instance_class: Object, class_class: Class, builder: builder, sample_size: 100, unchecked_classes: [])
said = Dir[File.join(root, "sig/sigfactory/**/spread*.rbs")].reduce({}) { |all, path| all.merge(File.read(path).scan(/def s(\d+): \(\) (?:\?\{ \(\?\) -> untyped \} )?-> (.*)$/).to_h) }
tally = Hash.new(0)
wrong = Hash.new { |hash, key| hash[key] = [] }
File.open(File.join(root, "rows.tsv"), "w") do |file|
  rows.each_with_index do |(value, form, _, lines), at|
    type = said[at.to_s] || "none"
    held = begin
      [Object.const_get("Spread#{at / 300}").new.public_send("s#{at}")]
    rescue StandardError => error
      error.class.name
    end
    verdict = if type == "untyped" || type == "none" then type
              elsif held.is_a?(String) then "raises"
              else (check.value(held.first, RBS::Parser.parse_type(type)) rescue false) ? "ok" : "HOLE" end
    tally[verdict] += 1
    file.puts [verdict, value, form, lines.join("; "), type, held.is_a?(String) ? held : held.first.inspect[0, 60]].join("\t")
    wrong[value] << [form, lines.last, type, held.first.inspect[0, 40]] if verdict == "HOLE"
  end
end
wrong.each do |value, found|
  puts "HOLE #{value} (#{said[own.index { _1.first == value }.to_s]}): #{found.size}  #{found.map { |form, target, type, is| "#{form} -> #{target}: #{type} is #{is}" }.first(ENV.fetch("SHOW", "3").to_i).join("; ")}"
end
puts "#{rows.size} defs: #{tally.map { |verdict, count| "#{count} #{verdict}" }.join(", ")}"
