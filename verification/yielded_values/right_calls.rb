# frozen_string_literal: true

# Right calls on what an enumerator of pairs hands a block with one parameter,
# and on what the call with the block gives back. Ruby runs each once and says
# the class of every value, and the method that is called on it is one of that
# class. So every line that a checker reports here is a false finding, and the
# question is which of them a change brings.
#
#   ruby right_calls.rb FOLDER [ONLY]     writes lib/right.rb, one def a call
#   ruby right_calls.rb FOLDER --names DIAGNOSTICS   names the defs reported
#
# FOLDER is new for the first form.
require "fileutils"
require "set"

SOURCES = {
  "words" => "%w[b a b]", "numbers" => "(1..3)", "table" => "{ a: 1, b: 2 }", "pairs" => "[[1, \"a\"], [2, \"b\"]]", "slices" => "%w[a b c].each_slice(2)",
  "each" => "%w[a b].each", "of_table" => "{ a: 1 }.each", "twice" => "%w[a b].each_with_index", "set" => "Set[1, 2]", "mapped" => "%w[a b].map"
}.freeze
PAIRS = { "each_with_index" => "", "with_index" => "(1)", "each_with_object" => "([])", "with_object" => "(3)" }.freeze
HANDS = %w[all? any? collect collect_concat count each filter_map find_index flat_map map none? one? take_while to_h uniq].freeze
FORMS = { "named" => "{ |x| BODY }", "close" => "{ |x|BODY }", "number" => "{ BODY }", "it" => "{ BODY }", "do" => "do |x|\n      BODY\n    end" }.freeze
VALUE = { "named" => "x", "close" => "x", "number" => "_1", "it" => "it", "do" => "x" }.freeze

# A call that the class of the value has, one level into a collection.
def used(name, value, deep: true)
  case value
  when String then "#{name}.upcase"
  when Integer then "#{name}.succ"
  when Symbol then "#{name}.length"
  when true, false then "!#{name}"
  when Array then deep && !value.empty? ? used("#{name}.#{value.last.is_a?(Array) || value.last.is_a?(Hash) ? "first" : "last"}", value.last.is_a?(Array) || value.last.is_a?(Hash) ? value.first : value.last, deep: !value.equal?(value.first)) : "#{name}.size"
  when Hash then deep && !value.empty? ? used("#{name}.keys.first", value.keys.first, deep: false) : "#{name}.size"
  else "#{name}.itself"
  end
end

folder = File.expand_path(ARGV.fetch(0))
if ARGV[1] == "--names"
  lines = File.readlines(File.join(folder, "lib/right.rb"))
  File.foreach(ARGV.fetch(2)) do |row|
    at = row[/right\.rb:(\d+):/, 1] or next
    puts "#{lines[0, at.to_i].reverse.find { _1.include?("def self.") }[/self\.(\w+[?]?\w*)/, 1]}  #{row.split(": ", 2).last}"
  end
  exit
end
raise "#{folder} is there" if File.exist?(folder)

defs = SOURCES.flat_map do |source_name, source|
  PAIRS.flat_map do |pairs, argument|
    next [] unless eval(source).respond_to?(pairs)

    HANDS.flat_map do |hand|
      FORMS.keys.map do |form|
        seen = []
        eval(source).public_send(pairs, *eval("[#{argument.delete("()")}]")).public_send(hand) { |x| (seen << x) && [x, 1] }
        call = used(VALUE[form], seen.first)
        body = { "to_h" => "[#{call}, 1]", "flat_map" => "[#{call}]", "collect_concat" => "[#{call}]", "take_while" => "#{call} != 0" }.fetch(hand, call)
        whole = "#{source}.#{pairs}#{argument}.#{hand} #{FORMS[form].sub("BODY", body)}"
        name = "#{source_name}_#{pairs}_#{hand.delete("?")}_#{form}"
        next if ARGV[1] && !name.match?(ARGV[1])

        "  def self.#{name}\n    #{form == "do" ? "x = 1\n    r = #{whole.gsub("|x|", "|y|").gsub(/\bx\b(?! =)/, "y")}" : "r = #{whole}"}\n    #{used("r", eval(whole))}\n  end\n"
      end
    end
  end
end
FileUtils.mkdir_p(File.join(folder, "lib"))
File.write(File.join(folder, "lib/right.rb"), "class Right\n#{defs.compact.join("\n")}end\n")
load File.join(folder, "lib/right.rb")
Right.singleton_methods(false).each { |name| Right.public_send(name) }
puts "#{defs.compact.size} right calls, all run"
