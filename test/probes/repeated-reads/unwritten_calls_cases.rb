# frozen_string_literal: true

# A reader of Ruby's library that is read again after a change that runs
# through a call the text does not write: Ruby asks an object for `to_s` in a
# text, for `===` in a case, for `to_ary` in a multiple assignment. The
# object holds the URI and takes its host away when it is asked.
#
#   bin/probe --checker scarp test/probes/repeated-reads/unwritten_calls_cases.rb
GAPS = {
  "control: nothing" => nil, "control: a text" => "\"a\#{1}\"", "control: a call" => "it.to_str",
  "a text" => "\"a\#{it}\"", "a symbol text" => ":\"a\#{it}\"", "a pattern text" => "/a\#{it}/", "a heredoc" => "<<~T\n  \#{it}\nT",
  "a spread" => "a, b = it", "a spread of a list" => "a, (b, c) = 1, it", "a splat in a list" => "[*it]", "a splat in a call" => "note(*it)", "a double splat" => "{ **it }", "a double splat in a call" => "note(**it)", "a block" => "[1].each(&it)",
  "a case" => "case 1\nwhen it then 1\nend", "a case of a list" => "case 1\nwhen 2, it then 1\nend", "a case of a splat" => "case 1\nwhen *it then 1\nend", "a case with in" => "case it\nin [a] then 1\nelse 2\nend", "a case with in, a hash" => "case it\nin { a: } then 1\nelse 2\nend",
  "a case with in, a value" => "case 1\nin ^it then 1\nelse 2\nend", "an in" => "it in [1]", "a for" => "for a in it do end", "a hash's key" => "{ it => 1 }", "a range" => "(it..it)", "a rescue" => "begin\n  raise \"a\"\nrescue *it, StandardError\n  1\nend",
  "puts" => "$stderr.print(it)", "print" => "print(it)", "format" => "format(\"%s\", it)", "String()" => "String(it)", "Array()" => "Array(it)", "Hash()" => "Hash(it)", "Integer()" => "Integer(it, exception: false)", "Float()" => "Float(it, exception: false)", "raise" => "(raise it rescue 1)",
  "a word and it" => "\"a\" + it", "a word compared" => "\"a\" == it", "a word in it" => "\"a\".include?(it)", "a word times it" => "\"a\" * it", "a word and a list" => "\"a%s\" % [it]", "a number and it" => "1 + it", "a number compared" => "1 == it", "a number below" => "(1 < it)", "a sum" => "[it].sum(\"a\")",
  "a join" => "[it].join", "a list compared" => "[1] == it", "a list and it" => "[1] + it", "a flatten" => "[it].flatten", "a list that has it" => "[it].include?(1)", "a hash of it" => "[it].hash", "a uniq" => "[it, it].uniq", "a sort" => "[it, it].sort", "a max" => "[it, it].max", "a to_h" => "[it].to_h", "a zip" => "[1].zip(it)",
  "an inspect" => "[it].inspect", "a not" => "!it", "a not equal" => "it != 1", "an and write" => "a = 1\na += it", "a dup" => "it.dup", "a lambda" => "lambda(&it)", "a comparison" => "it > 1", "a between" => "it.between?(1, 2)", "a freeze" => "it.freeze", "a respond_to" => "it.respond_to?(:abc)", "a method missing" => "it.anything", "a global" => "$stdout = it\n$stdout = STDOUT",
  "defined" => "defined?(it.foo)", "a constant missing" => "Shaker::MISSING", "a new" => "Shaker::Late.new", "an ensure" => "begin\n  1\nensure\n  \"\#{it}\"\nend", "a class body" => "Class.new(Shaker::Base)", "a flip" => "nil if (it == 1)..(it == 1)"
}.freeze
ANSWERS = {
  %w[to_s inspect to_str] => '"s"', %w[to_ary to_a deconstruct] => "[1, 2]", %w[to_hash to_h deconstruct_keys] => "{ a: 1 }", %w[to_proc] => "proc { 1 }", %w[hash <=> to_int to_i write] => "1", %w[to_f] => "1.0",
  %w[coerce] => "[1, 1]", %w[exception] => 'RuntimeError.new("a")', %w[=== == eql?] => "true", %w[!] => "false", %w[freeze initialize_copy method_missing] => "nil", %w[each] => "1", %w[respond_to_missing?] => "false"
}.flat_map { |names, value| names.map { [_1, value] } }.to_h.freeze
SHAKER = <<~RUBY
  class Shaker
    include Comparable

    def initialize(uri) = (@uri = uri)
  #{ANSWERS.map { |name, value| "\n  def #{name}(*)\n    @uri.host = nil\n    #{value}\n  end" }.join("\n")}
  end
RUBY
HELD = <<~RUBY
  class Shaker
    class << self
      attr_accessor :held

      def const_missing(name) = (held.host = nil)
    end

    class Late
      def initialize = (Shaker.held.host = nil)
    end

    class Base
      def self.inherited(other) = (Shaker.held.host = nil)
    end
  end
RUBY
text = lambda do |test, gap|
  "require \"uri\"\n#{SHAKER}#{HELD if gap.to_s.include?("Shaker")}\nclass Q\n  def get\n    uri = URI::HTTP.build(host: \"a\")\n    it = Shaker.new([uri].fetch(0))\n#{"    Shaker.held = [uri].fetch(0)\n" if gap.to_s.include?("Shaker")}    #{test}\n" \
    "#{gap.to_s.gsub(/^(?=.)(?!T$)/, "    ")}\n    uri.host\n  end\n\n  private\n\n  def note(*, **) = 1\nend\n".gsub(/\bit\b/, "one")
end
CASES = GAPS.map { |name, gap| [name, text.("return \"\" unless uri.host", gap), "Q.new.get", "Q#get"] }.freeze
