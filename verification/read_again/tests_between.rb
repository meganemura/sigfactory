# frozen_string_literal: true

# More ways to learn something of a value before it is read again, and more
# calls that change it in between, beside test/probes/repeated-reads. The
# second read gives nil in each case but the controls.
#
#   bin/probe --checker scarp verification/read_again/tests_between.rb
CLEAR = "other.host = nil"
TESTS = {
  "a variable in a condition" => "return \"\" unless (@name = uri.host)", "a pattern kept" => "held = (uri.host in String)\nreturn \"\" unless held", "a test kept" => "held = uri.host.nil?\nreturn \"\" if held", "a not kept" => "held = !uri.host\nreturn \"\" if held", "an and kept" => "held = uri.host && 1\nreturn \"\" unless held",
  "a pair" => "return \"\" unless (a, b = uri.host, 1)", "a rescue in it" => "return \"\" unless (uri.host rescue nil)", "a begin" => "return \"\" unless begin\n  uri.host\nend", "a last of two" => "return \"\" unless (1; uri.host)", "a ternary in it" => "return \"\" unless (rand < 2 ? uri.host : uri.host)", "a case in it" => "return \"\" unless (case 1 when 1 then uri.host end)",
  "a match" => "return \"\" unless uri.host =~ /a/", "a match, the other way" => "return \"\" unless /a/ =~ uri.host", "a match?" => "return \"\" unless /a/.match?(uri.host)", "an equal" => "return \"\" unless uri.host == \"a\"", "an equal, the other way" => "return \"\" unless \"a\" == uri.host", "an include" => "return \"\" unless [\"a\"].include?(uri.host)",
  "then" => "return \"\" unless uri.host.then { _1 }", "itself" => "return \"\" unless uri.host.itself", "a tap" => "return \"\" unless uri.host.tap { 1 }", "a safe call in an if" => "return \"\" unless uri.host&.size", "an instance_of" => "return \"\" unless uri.host.instance_of?(String)", "a frozen" => "return \"\" if uri.host.frozen? && uri.host.nil?",
  "a raise" => "raise \"a\" unless uri.host", "an or raise" => "uri.host or raise \"a\"", "a fetch" => "uri.host || raise(\"a\")", "a list tested" => "return \"\" unless [uri.host].all?", "a list compacted" => "return \"\" if [uri.host].compact.empty?", "a pattern of a list" => "[uri.host] => [String]", "a pattern of a call" => "uri => { host: String } rescue nil\nreturn \"\" unless uri.host",
  "a case of two" => "case [uri.host, 1]\nin [String, 1] then 1\nelse return \"\"\nend", "a when of nil" => "case uri.host\nwhen nil then return \"\"\nend", "a when of a list" => "case uri.host\nwhen *[nil] then return \"\"\nend", "a next" => "[1].each { next unless uri.host }", "a write by it" => "uri.host = uri.host", "a write of a word" => "uri.host = \"b\"", "a write by safe" => "uri&.host = \"b\"", "an op write" => "uri.host += \"b\"", "an and write" => "uri.host &&= \"b\""
}.freeze
CHANGES = {
  "a safe setter" => "other&.host = nil", "a setter of two" => "other.host, a = nil, 1", "a send" => "other.send(:host=, nil)", "a method object" => "other.method(:host=).call(nil)", "tap" => "other.tap { _1.host = nil }", "hostname=" => "(other.hostname = nil) rescue other.host = nil", "a variable set" => "other.instance_variable_set(:@host, nil)",
  "select" => "[other].each { |each| each.host = nil }", "a hash" => "{ a: other }.each_value { _1.host = nil }", "a scheme too" => "other.scheme = \"ftp\"\nother.host = nil", "a lambda" => "->(each) { each.host = nil }.(other)", "a proc in a list" => "[-> { other.host = nil }].each(&:call)", "in a condition" => "1 if (other.host = nil)", "in an argument" => "note((other.host = nil))",
  "in a text" => "\"\#{other.host = nil}\"", "in a rescue" => "begin\n  raise \"a\"\nrescue StandardError\n  other.host = nil\nend", "in an ensure" => "begin\n  1\nensure\n  other.host = nil\nend", "a word's own method" => "\"a\".wipe(other)", "a word's own method, no argument" => "$held = other\n\"a\".wipe_held", "a word's own method, by alias" => "$held = other\n\"a\".wipe_too", "a word's own, a known name" => "$held = other\n\"a\".swapcase",
  "a word's method with a block" => "\"a\".each_char { other.host = nil }", "a number's block" => "1.times { other.host = nil }", "a word's block by &" => "$held = other\n\"a\".each_char(&WIPE)", "a number's block by &" => "$held = other\n1.times(&WIPE)", "a word replaced by a call" => "$held = other\n\"a\".gsub(/a/, &WIPE)", "a hash's default" => "$held = other\nHash.new { |_, _| $held.host = nil }[:a]", "a sort_by" => "$held = other\n[1].sort_by(&WIPE)"
}.freeze
OWN = <<~RUBY
  require "uri"
  class String
    define_method(:wipe) { |each| each.host = nil }
    define_method(:wipe_held) { $held.host = nil }
    alias_method :wipe_too, :wipe_held
  end
  WIPE = ->(*) { $held.host = nil; 1 }
RUBY
text = lambda do |test, change|
  own = "require \"uri\"\n"
  own = OWN if change.to_s.match?(/wipe|WIPE/)
  own += "class String\n  define_method(:swapcase) { $held.host = nil }\nend\n" if change.to_s.include?("swapcase")
  "#{own}class Q\n  def get\n    uri = URI::HTTP.build(host: \"a\")\n    other = [uri].fetch(0)\n#{"#{test}\n#{change}".gsub(/^(?=.)/, "    ")}\n    uri.host\n  end\n\n  private\n\n  def note(*) = 1\nend\n"
end
IF = "return \"\" unless uri.host"
CASES = [["control", text.(IF, ""), "Q.new.get", "Q#get"], *TESTS.map { |name, test| [name, text.(test, CLEAR), "Q.new.get", "Q#get"] }, *CHANGES.map { |name, change| ["changed by #{name}", text.(IF, change), "Q.new.get", "Q#get"] }].freeze
