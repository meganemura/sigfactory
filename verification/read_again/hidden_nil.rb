# frozen_string_literal: true

# `note ? note.upcase : ""` is right where two calls of `note` give one value,
# and a call on nil where they do not. Each case here is a class whose def
# `get` tests the reader and calls a method on it after something ran. Ruby
# says which of them call a method on nil, and `sigfactory check` must refuse
# those and may pass the others.
#
#   SIGFACTORY=<checkout> [CHECKER=steep] bundle exec ruby -W0 hidden_nil.rb FOLDER   # a new folder
require "fileutils"
require "open3"

# The body of a class, with the reader `note`.
KEPT = "def initialize(flag)\n  @note = flag ? Made.word : nil\n  @list = Made.words\n  @other = Made.word\nend\n"
READERS = {
  "a variable" => "def note = @note", "a memo" => "def note = @note ||= made\ndef made = @other.empty? ? nil : @other", "a condition" => "def note = @other.empty? ? nil : @note", "a text of it" => "def note\n  \"\#{@note}!\" if @note\nend",
  "through another" => "def note = inner\ndef inner = @note", "of a list" => "def note = @list.last", "a local in it" => "def note\n  text = @note\n  text\nend"
}.freeze
AFTER = {
  "nothing" => "", "a write" => "@note = @other = nil\n@list = Made.none", "a method that writes" => "forget", "a method that writes, on self" => "self.forget", "a send" => "send(:forget)", "a method in a block" => "[1].each { forget }", "a method by &" => "[self].each(&:forget)",
  "self handed on" => "Helper.new.clear(self)", "self in a list" => "Helper.new.clear_all([self])", "self in a hash" => "Helper.new.clear_named(one: self)", "a helper that knows it" => "helper = Helper.new(self)\nhelper.run", "a lambda" => "go = -> { forget }\ngo.call", "a lambda, .()" => "go = method(:forget)\ngo.()", "a yield" => "run { forget }",
  "a text of self" => "\"\#{self}\"", "a text of another" => "other = Helper.new(self)\n\"\#{other}\"", "a spread" => "a, b = self", "a splat" => "[*self]", "a case" => "case 1\nwhen self then 1\nend", "a compare" => "1 == self", "a compare, self first" => "self == 1", "a puts" => "$stderr.puts(self) if false\nformat(\"%s\", self)",
  "an array of" => "Array(self)", "a loop" => "2.times { note&.size\n  forget }", "an ivar set" => "instance_variable_set(:@note, nil)\n@other = nil\n@list = Made.none", "a list emptied" => "@list.clear\n@note = nil\n@other = nil", "a list popped" => "@list.pop\n@list.pop\n@note = nil\n@other = nil", "a setter" => "self.all = nil", "an or write" => "@note &&= nil\n@other &&= nil\n@list = Made.none"
}.freeze
SHAPES = {
  "if" => "if note\nGAP\nnote.upcase\nelse\n\"\"\nend", "ternary" => "note ? (\nGAP\nnote.upcase) : \"\"", "return" => "return \"\" unless note\nGAP\nnote.upcase", "nil?" => "return \"\" if note.nil?\nGAP\nnote.upcase", "and" => "note && begin\nGAP\nnote.upcase\nend",
  "case" => "case note\nwhen nil then \"\"\nelse\nGAP\nnote.upcase\nend", "in an argument" => "return \"\" unless note\nput((\nGAP\n1), note.upcase)", "in a block" => "return \"\" unless note\nGAP\n[1].map { note.upcase }.first", "twice" => "return \"\" unless note\nnote.size\nGAP\nnote.upcase"
}.freeze
COMMON = "def forget\n  @note = nil\n  @other = nil\n  @list = Made.none\nend\ndef all=(value)\n  forget\nend\ndef run = yield\ndef put(one, two) = two\ndef to_s = \"\#{forget}s\"\ndef to_ary = [forget, 1]\ndef to_a = [forget, 1]\ndef ===(other)\n  forget\n  true\nend\n"
HELPER = "class Made\n  def self.word = \"a b\".split.first.to_s\n  def self.words = \"a b\".split\n  def self.none = \"\".split\nend\n\nclass Helper\n  def initialize(card = nil) = (@card = card)\n  def clear(card) = card.forget\n  def clear_all(cards) = cards.each(&:forget)\n  def clear_named(one:) = one.forget\n  def run = @card.forget\n  def to_s = \"\#{@card.forget}\"\nend\n"
indent = ->(text, by) { text.gsub(/^(?=.)/, " " * by) }
rows = READERS.flat_map do |reader, defs|
  AFTER.flat_map { |after, gap| SHAPES.map { |shape, body| [[reader, after, shape], defs, body.sub("GAP", gap)] } }
end
# A reader that a subclass, a module, or the object itself answers otherwise,
# and readers that give another value each time.
TURN = "def turn\n  @turn = !@turn\n  @turn ? Made.word : nil\nend\n"
odd = {
  "an inner one a subclass answers" => ["def note = inner\ndef inner = @note", "class CaseN::Low < CaseN\n  #{TURN.gsub("\n", "\n  ")}\n  def inner = turn\nend\nNEW = CaseN::Low.new(true)"],
  "an inner one a module answers" => ["def note = inner\ndef inner = @note", "module LayN\n  #{TURN.gsub("\n", "\n  ")}\n  def inner = turn\nend\nCaseN.prepend(LayN)\nNEW = CaseN.new(true)"],
  "an inner one the object answers" => ["def note = inner\ndef inner = @note", "NEW = CaseN.new(true)\ndef NEW.inner\n  @turn = !@turn\n  @turn ? \"a\".dup : nil\nend"],
  "a subclass answers" => ["def note = @note", "class CaseN::Low < CaseN\n  #{TURN.gsub("\n", "\n  ")}\n  def note = turn\nend\nNEW = CaseN::Low.new(true)"],
  "a sample" => ["def note = [\"a\", nil].sample(random: Random.new(@seed = (@seed || 1) + 1))", "NEW = CaseN.new(true)"],
  "a reader a subclass writes" => ["attr_reader :inner\ndef note = @inner || inner", "class CaseN::Low < CaseN\n  #{TURN.gsub("\n", "\n  ")}\n  def inner = turn\nend\nNEW = CaseN::Low.new(true)"],
  "a cycle" => ["def note = (@each ||= [\"a\", nil].cycle).next", "NEW = CaseN.new(true)"], "a shift" => ["def note = @list.shift", "NEW = CaseN.new(true)"], "a random" => ["def note = [\"a\", nil][(@at = (@at || 1) + 1) % 2]", "NEW = CaseN.new(true)"],
  "a memo of another" => ["def note = (@at ||= nil) || turn", "class CaseN\n  #{TURN.gsub("\n", "\n  ")}\nend\nNEW = CaseN.new(true)"], "an and of a turn" => ["def note\n  turn && \"a\"\nend", "class CaseN\n  #{TURN.gsub("\n", "\n  ")}\nend\nNEW = CaseN.new(true)"],
  "a block that turns" => ["def note = [1].map { turn }.first", "class CaseN\n  #{TURN.gsub("\n", "\n  ")}\nend\nNEW = CaseN.new(true)"], "a text's method" => ["def note = @note&.slice!(0)", "NEW = CaseN.new(true)"], "a text's []" => ["def note\n  @other << \"x\"\n  @other[2, @other.size].then { _1.size.odd? ? _1 : nil }\nend", "NEW = CaseN.new(true)"],
  "a match" => ["def note = @list.grep(/b/) { @list.clear; _1 }.first", "NEW = CaseN.new(true)"], "a constant" => ["LIST = [\"a\"]\ndef note = LIST.first", "NEW = CaseN.new(true)", "LIST.clear"], "a constant of another" => ["LIST = [\"a\"]\ndef note = LIST.first", "NEW = CaseN.new(true)", "one = LIST\none.clear"], "ENV" => ["def note = ENV[\"READ_AGAIN\"]", "ENV[\"READ_AGAIN\"] = \"a\"\nNEW = CaseN.new(true)", "ENV.delete(\"READ_AGAIN\")"], "ENV, a copy" => ["def note = ENV[\"READ_AGAIN\"]", "ENV[\"READ_AGAIN\"] = \"a\"\nNEW = CaseN.new(true)", "ENV.replace({})"]
}
odd.each { |name, (defs, after, gap)| SHAPES.first(4).each { |shape, body| rows << [["odd", name, shape], defs, body.sub("GAP", gap.to_s), after] } }
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
rows = rows.select { |name, *| only.nil? || name.join(" / ").match?(only) }
rows = rows.each_with_index.select { |_, at| at % ENV.fetch("PART", "0/1").split("/")[1].to_i == ENV.fetch("PART", "0/1").to_i }.map(&:first)
root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root)

FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
File.write(File.join(root, "lib/helper.rb"), HELPER)
files = rows.each_with_index.map do |(name, defs, body, after), at|
  whole = "#{KEPT}#{defs}\n#{COMMON}\ndef get\n#{indent.(body, 2)}\nend"
  # A list that changes takes the types of its def away, so only the readers
  # that ask it have one.
  whole = whole.gsub(/^ *@list(?: = Made\.\w+|\.\w+)\n/, "") unless defs.include?("@list")
  text = "class Case#{at}\n#{indent.(whole, 2)}\nend\n"
  text += after.gsub("CaseN", "Case#{at}").gsub("LayN", "Lay#{at}").gsub(/\bNEW\b/, "NEW#{at}") + "\n" if after
  RubyVM::InstructionSequence.compile(text) rescue abort("#{name}: #{$!.message}\n#{text}")
  File.write(File.join(root, "lib/case#{at}.rb"), text)
  [name, text, !after.nil?]
end
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
said = %w[init rbs check].map do |command|
  Open3.capture2e({ "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", command, *("--no-baseline" if command == "check"), chdir: root).first
end.last
File.write(File.join(root, "said.txt"), said)
refused = said.scan(%r{lib/case(\d+)\.rb:(\d+)}).group_by(&:first).transform_values { |all| all.map { _1.last.to_i } }
eval(HELPER, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
tally = Hash.new(0)
missed = []
File.open(File.join(root, "rows.tsv"), "w") do |out|
  files.each_with_index do |(name, text, made), at|
    eval(text, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
    it = made ? Object.const_get("NEW#{at}") : Object.const_get("Case#{at}").new(true)
    failed = begin
      it.get
      false
    rescue NoMethodError => error
      error.receiver.nil?
    rescue StandardError
      false
    end
    lines = text.lines.each_with_index.select { |line, _| line.include?("note.upcase") }.map { _1.last + 1 }
    told = refused.fetch(at.to_s, []).intersect?(lines)
    typed = File.read(File.join(root, "sig/sigfactory/case#{at}.rbs"))[/def note: .* -> (.*)$/, 1] rescue "none"
    verdict = failed ? (told ? "found" : (typed == "untyped" ? "untyped" : "MISSED")) : (told ? "false finding" : "quiet")
    tally[verdict] += 1
    out.puts [verdict, *name, typed].join("\t")
    missed << [name, typed] if verdict == "MISSED"
  end
end
missed.group_by { |(reader, after, _), _| [reader, after] }.each { |key, all| puts "MISSED #{key.join(" / ")}: #{all.size} (#{all.map { _1.first.last }.join(", ")}) #{all.first.last}" }
puts "#{files.size} defs: #{tally.map { |verdict, count| "#{count} #{verdict}" }.join(", ")}"
