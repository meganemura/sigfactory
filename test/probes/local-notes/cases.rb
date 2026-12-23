# frozen_string_literal: true

# A def says to the checker that a local is untyped where the checker does not
# follow its writes. Each way to write the local meets each way to read it, and
# the read must hold the String the local has at run time.
WRITES = {
  "block" => "[1].each { x = \"a\" }",
  "do block" => "[1].each do |i|\n      x = \"a\" if i\n    end",
  "lambda" => "hand = -> { x = \"a\" }\n    hand.call",
  "loop" => "n = 0\n    while n < 1\n      x = \"a\"\n      n += 1\n    end",
  "pair" => "x, _y = [\"a b\".split.first, 2].itself",
  "rescue" => "begin\n      raise \"b\"\n    rescue => x\n    end\n    [1].each { x = \"a\" }",
  "rescue body" => "begin\n      raise \"b\"\n    rescue\n      x = \"a\"\n    end",
  "ensure" => "begin\n      nil\n    ensure\n      x = \"a\"\n    end",
  "for" => "for x in [\"a\"] do end",
  "pattern" => "{ k: \"a\" } => { k: x }",
  "capture" => "/(?<x>a)/ =~ \"a\"",
  "text" => "\"\#{x = \"a\"}\"",
  "or write" => "[1].each { x = nil; x ||= \"a\" }",
  "partly" => "x = [1].empty? ? 2 : open_value"
}.freeze
READS = {
  "itself" => "x",
  "list" => "[x]",
  "copy" => "y = x\n    y",
  "copy in a list" => "y = [x]\n    y.first",
  "truth" => "x ? x : 1",
  "and" => "x && x",
  "or" => "x || 1",
  "not" => "!x ? 1 : x",
  "nil?" => "x.nil? ? 1 : x",
  "is_a?" => "x.is_a?(Integer) ? 1 : x",
  "case" => "case x\n    when Integer then 1\n    else x\n    end",
  "===" => "Integer === x ? 1 : x",
  "equal" => "x == 1 ? 1 : x",
  "condition write" => "if (y = x)\n      y\n    else\n      1\n    end",
  "returned" => "return x if x\n    1",
  "block" => "[1].map { x }.first",
  "lambda" => "-> { x }.call",
  "handed on" => "same(x)",
  "kept" => "@x = x\n    @x",
  "call" => "x.itself",
  "text" => "\"\#{x}\".empty? ? 1 : x",
  "hash" => "{ a: x }",
  "again" => "x = x\n    x"
}.freeze
# A test of the class or of nil before the write: the checker keeps what it
# said past the write.
TESTS = {
  "is_a? first" => ["return 1 unless x.is_a?(Integer)", "x"],
  "nil? first" => ["return 1 if x.nil?", "x"],
  "case first" => ["case x\n    when String then return 1\n    end", "x"],
  "truth first" => ["return 1 unless x", "x"],
  "write in a condition" => ["return 1 unless (x = 2)", "x"],
  "and first" => ["x.is_a?(Integer) && [1].size", "x"]
}.freeze
CASES = [
  *WRITES.flat_map do |write, how|
    READS.map do |read, what|
      ["#{write}, #{read}", "class Q\n  def get\n    x = 1\n    #{how}\n    #{what}\n  end\n\n  private\n\n  def same(value) = value\n  def open_value = JSON.parse(\"[\\\"a\\\"]\").first\nend\nrequire \"json\"", "Q.new.get", "Q#get"]
    end
  end,
  *WRITES.flat_map do |write, how|
    TESTS.map do |test, (first, what)|
      ["#{test}, #{write}", "class Q\n  def get\n    x = 1\n    #{first}\n    #{how}\n    #{what}\n  end\n\n  private\n\n  def open_value = JSON.parse(\"[\\\"a\\\"]\").first\nend\nrequire \"json\"", "Q.new.get", "Q#get"]
    end
  end
].freeze
