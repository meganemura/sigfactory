# frozen_string_literal: true

# Which literals come back from the text that RBS writes for them, alone and
# in a union that sigfactory reads as text (Results.spelled).
#
#   SIGFACTORY=<checkout> ruby spellings.rb     in sigfactory's bundle
$LOAD_PATH.unshift("#{ENV.fetch("SIGFACTORY")}/lib")
require "rbs"
require "sigfactory/results"
WORDS = ["asc", "a?", "a!", "a=", "A", "Ab", "_a", "nil", "true", "self", "untyped", "end", "+", "[]", "[]=", "<=>", "==", "!", "!=", "=~", "**", "+@", "`", "@a", "@@a", "$a", "a b", "a-b", "a | b", "a) | (b", "a\"b", "a'b", "a\nb", "a\\b", "a\#{b}", "a\#b", "\#@a", "é", "a, b", "a => b", "1", "", "\e[0m", "\u0001", "a:b", "::Array[", "名"].freeze
INTEGERS = [0, 1, -1, 1000, 255, 123_456_789_012_345_678_901_234_567_890, -5].freeze
back = lambda do |value|
  text = RBS::Types::Literal.new(literal: value, location: nil).to_s
  read = RBS::Parser.parse_type(text, require_eof: true)
  return "reads as #{read.class.name.split("::").last} #{read}" unless read.is_a?(RBS::Types::Literal)
  return "reads as #{read.literal.inspect}" unless read.literal.eql?(value)

  arms = Sigfactory::Results.spelled("(#{text} | ::Integer)")
  arms == [text, "::Integer"] || arms == ["::Integer", text] ? nil : "in a union: #{arms.inspect}"
rescue RBS::ParsingError
  "does not parse"
end
{ "symbols" => WORDS.map(&:to_sym), "integers" => INTEGERS, "texts" => WORDS }.each do |kind, all|
  wrong = all.to_h { [_1, back.(_1)] }.compact
  puts "#{kind}: #{all.size}, #{wrong.size} do not come back"
  wrong.each { |value, why| puts "  #{value.inspect}: #{why}" }
end
