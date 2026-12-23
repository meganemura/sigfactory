# frozen_string_literal: true

# Calls of methods whose parameter takes any value, for the rule that writes
# `top` there, with a second overload for the body where the body calls
# something on it. Every call runs in Ruby, so a line of `sigfactory check`
# that the switch brings is a false finding. The mistakes at the end are
# reported without the switch, and have to stay.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 callers.rb FOLDER    # a new folder
#
# One caller that reads otherwise takes `top` away from a method, so all the
# forms together say little of each: FORMS=<pattern> takes some of them, and
# MISTAKES=none leaves the mistakes out, which are such callers too.
require "fileutils"
require "json"
require "open3"
require "prism"

# Methods of one parameter that takes any value: the parameters, the body.
BODIES = {
  "text" => ["x", "\"\#{x}\""], "to_s" => ["x", "x.to_s"], "test" => ["x", "x ? 1 : 2"], "back" => ["x", "x"], "nil" => ["x", "x.nil? ? 1 : x"], "equal" => ["x", "x == 1"], "kind" => ["x", "x.is_a?(String) ? x.upcase : 1"],
  "list" => ["x", "[x]"], "two" => ["x, y", "x.to_s + y.to_s"], "one_of_two" => ["x, y", "x.nil? ? 1 : y.size"], "default" => ["x = nil", "x.to_s"], "keyword" => ["x:", "x.to_s"], "keyword_default" => ["x: 1", "x ? 1 : 2"], "key_and_place" => ["y, x: nil", "x.nil? ? y : 1"],
  "yields" => ["x", "yield x.nil? ? 1 : 2"], "yields_plain" => ["x", "yield 1 if x\n2"], "yields_it" => ["x, y", "yield(y + 1) if x.nil?\nx.to_s"], "block" => ["x, &run", "run ? run.call(1) : x.to_s"], "handed" => ["x", "to_s_of(x)"], "handed_or" => ["x", "to_s_of(x || 1)"], "key" => ["x", "{ a: 1 }.key?(x)"],
  "early" => ["x", "return 1 if x.nil?\nx.to_s"], "rest" => ["x, *all", "x.nil? ? all.size : 1"], "words" => ["x, **all", "x.nil? ? all.size : 1"], "unused" => ["x", "1"], "written" => ["x", "x = x.to_s\nx.size"], "dug" => ["x", "y = x\ny.inspect"], "case" => ["x", "case x\nwhen String then x.size\nelse 0\nend"]
}.freeze
COUNT = ->(name) { BODIES.fetch(name).first }
# Calls, by the way the value is written. %s is the method's name with its
# receiver, and VALUE the value.
VALUES = { "an Integer" => "1", "a String" => "\"a\"", "nil" => "nil", "an Object" => "Object.new", "a Symbol" => ":a", "a list" => "[1, \"a\"]", "a Hash" => "{ a: 1 }", "a class" => "String", "self" => "self", "a lambda" => "-> { 1 }", "one of two" => "[1, nil].first", "untyped" => "JSON.parse(\"[1]\").first", "true" => "true", "a record" => "Row.new(1)" }.freeze
FORMS = {
  "a call" => "IT.NAME(VALUE)", "a safe call" => "IT&.NAME(VALUE)", "a block" => "IT.NAME(VALUE) { 1 }", "a block that takes" => "IT.NAME(VALUE) { |n| n }", "a block, a number" => "IT.NAME(VALUE) { |n| n.to_s }", "a block of nil" => "IT.NAME(VALUE) { nil }", "a block by a symbol" => "IT.NAME(VALUE, &:to_s)", "a block by a proc" => "run = proc { 1 }\nIT.NAME(VALUE, &run)",
  "a block's own" => "IT.NAME(VALUE) do |n|\n  next 1 if n.nil?\n  n\nend", "no block" => "IT.NAME(VALUE, &nil)", "a splat" => "all = [VALUE]\nIT.NAME(*all)", "in each" => "[VALUE].each { |one| IT.NAME(one) }", "in map" => "[VALUE].map { IT.NAME(_1) }", "a method object" => "[VALUE].map(&IT.method(:NAME))", "send" => "IT.public_send(:NAME, VALUE)",
  "then" => "VALUE.then { |one| IT.NAME(one) }", "kept" => "done = IT.NAME(VALUE)\ndone.to_s", "in a list" => "[IT.NAME(VALUE)]", "nested" => "IT.NAME(IT.NAME(VALUE))", "a local" => "one = VALUE\none = 2 if one.nil?\nIT.NAME(one)", "below" => "Below.new.NAME(VALUE)", "below, by super" => "Super.new.NAME(VALUE)", "or" => "IT.NAME(VALUE) || 1", "a text" => "\"\#{IT.NAME(VALUE)}\"", "break" => "IT.NAME(VALUE) { break 2 }", "a block with two" => "IT.NAME(VALUE) { |n, more| more || n }"
}.select { |name, _| ENV["FORMS"].nil? || name.match?(ENV["FORMS"]) }.freeze
MISTAKES = { "too many" => "IT.NAME(VALUE, 2, 3, 4)", "none" => "IT.NAME", "on the answer" => "IT.NAME(VALUE).nowhere", "in the block" => "IT.NAME(VALUE) { |n| n.nowhere }", "in the block, own" => "IT.NAME(VALUE) { Row.new(1).nowhere }", "a keyword" => "IT.NAME(VALUE, nowhere: 1)" }.freeze

indent = ->(text, by) { text.gsub(/^(?=.)/, " " * by) }
given = lambda do |name, value|
  case name
  when "two", "one_of_two", "yields_it" then "#{value}, #{name == "one_of_two" ? "\"b\"" : "3"}"
  when "keyword", "keyword_default" then "x: #{value}"
  when "key_and_place" then "1, x: #{value}"
  else value
  end
end
write = lambda do |form, name, value|
  text = given.(name, value)
  # A splat, a method object, and a local hold one plain value.
  return if text != value && form.match?(/\*all|method\(|one\b|_1/)

  form.gsub("NAME", "go_#{name}").gsub("IT", "Held.new").gsub("VALUE") { text }
end
# Three values for each method and form, taken in turn: all of them together
# are ten thousand calls.
calls = BODIES.keys.each_with_index.flat_map do |name, at|
  FORMS.each_with_index.flat_map { |(form, text), of| VALUES.to_a.rotate(at + (of * 3)).first(ENV.fetch("VALUES", "3").to_i).filter_map { |kind, value| code = write.(text, name, value) and [name, form, kind, code] } }
end
mistakes = BODIES.keys.flat_map { |name| MISTAKES.filter_map { |form, text| code = write.(text, name, "1") and [name, form, "a mistake", code] } }.select { |row| Prism.parse(row[3]).success? && ENV["MISTAKES"] != "none" }
held = "class Held\n#{BODIES.map { |name, (places, body)| "  def go_#{name}(#{places})\n#{indent.(body, 4)}\n  end\n" }.join}  def to_s_of(one) = one.to_s\nend\nclass Below < Held\nend\nclass Super < Held\n  def go_text(x) = super(x)\n  def go_to_s(x) = super(x)\nend\nclass Row\n  def initialize(n) = @n = n\n  attr_reader :n\nend\n"
root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root)

FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
File.write(File.join(root, "lib/held.rb"), "require \"json\"\n#{held}")
eval("require \"json\"\n#{held}") # rubocop:disable Security/Eval
right = calls.select do |_, _, _, code|
  eval("Class.new { def go\n#{code}\nend }.new.go") # rubocop:disable Security/Eval
  true
rescue StandardError
  false
end
places = {}
(right + mistakes).each_slice(200).with_index do |slice, part|
  text = +"class Calls#{part}\n"
  slice.each_with_index do |row, at|
    from = text.lines.size + 1
    text << "  def go_#{at}\n#{indent.(row[3], 4)}\n  end\n"
    places[["calls#{part}.rb", from..text.lines.size]] = row
  end
  File.write(File.join(root, "lib/calls#{part}.rb"), "#{text}end\n")
end
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
run = lambda do |switch, *command|
  Open3.capture2e({ "SIGFACTORY_INTERFACES" => switch, "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", *command, chdir: root)
end
run.(nil, "init")
said = [nil, "1"].map do |switch|
  FileUtils.rm_rf([File.join(root, "sig/sigfactory"), File.join(root, ".sigfactory")])
  text, state = run.(switch, "rbs")
  abort text unless state.success?
  FileUtils.cp(File.join(root, "sig/sigfactory/held.rbs"), File.join(root, "held#{switch}.txt"))
  run.(switch, "check", "--no-baseline").first.scan(%r{lib/(\w+\.rb):(\d+)[^ ]* (.*)}).group_by { |file, line, _| places.find { |(path, lines), _| path == file && lines.cover?(line.to_i) }&.last || [file, line] }
end
fresh = said[1].keys - said[0].keys
fresh.each { |row| puts "NEW   #{row.first(3).join(" / ").ljust(48)} #{said[1][row].first.last[0, 130]}" }
gone = (said[0].keys - said[1].keys)
gone.each { |row| puts "GONE  #{row.first(3).join(" / ").ljust(48)} #{said[0][row].first.last[0, 130]}" }
tops = File.read(File.join(root, "held1.txt")).split(/^  def /).filter_map { |text| text[/\Ago_(\w+): .*\btop\b/m, 1] }
puts "#{right.size} right calls, #{mistakes.size} mistakes; `top` on #{tops.size} of #{BODIES.size} methods, not on #{(BODIES.keys - tops).join(", ")}"
puts "#{fresh.size} new lines, #{gone.size} gone; #{said[0].keys.count { _1[2] == "a mistake" }} and #{said[1].keys.count { _1[2] == "a mistake" }} mistakes reported"
