# frozen_string_literal: true

# A method whose result can be nil, which a caller tests and then calls again:
# `note ? note.upcase : ""`. With `infer_types` on the result gets the type
# `String?`, and the checkers forget the test before the second call. Every
# caller runs in Ruby, and every method gives the same value each time.
#
#   CHECKERS="scarp steep" ruby called_twice.rb FOLDER      in sigfactory's bundle, with SIGFACTORY=<checkout>
require "fileutils"
require "open3"
SOURCES = {
  "a call" => "def note = \"a b\".split.first", "a branch" => "def note = (\"a\" if ENV.key?(\"PATH\"))", "a find" => "def note = %w[a b].find { |word| word.size == 1 }", "a match" => "def note = \"a b\"[/a/]",
  "a memo" => "def note = @note ||= \"a b\".split.first", "an instance variable" => "def initialize = @note = \"a b\".split.first\n  def note = @note", "attr_reader" => "def initialize = @note = \"a b\".split.first\n  attr_reader :note",
  "a constant's" => "WORDS = %w[a b].freeze\n  def note = WORDS.first", "a class's own" => "def self.first_note = \"a b\".split.first\n  def note = self.class.first_note"
}.freeze
CALLERS = {
  "a ternary" => "note ? note.upcase : \"\"", "a modifier" => "note.upcase if note", "and" => "note && note.upcase", "a guard" => "return \"\" unless note\n    note.upcase", "nil?" => "note.nil? ? \"\" : note.upcase", "in a string" => "\"\#{note.upcase if note}\"",
  "another's" => "desk = self.class.new\n    desk.note ? desk.note.upcase : \"\"", "a local" => "note = self.note\n    note ? note.upcase : \"\"", "a local in the test" => "(word = note) ? word.upcase : \"\"", "a safe call" => "note&.upcase"
}.freeze
root = File.expand_path(ARGV.fetch(0))
gem = ENV.fetch("SIGFACTORY")
FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
text = SOURCES.each_value.with_index.map { |source, s| "class Desk#{s}\n  #{source}\n#{CALLERS.each_value.with_index.map { |caller, i| "  def go_#{i}\n    #{caller}\n  end\n" }.join}end\n" }.join
File.write(File.join(root, "lib/twice.rb"), text)
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
File.write(File.join(root, "twice.gemspec"), "Gem::Specification.new { |s| s.name = \"twice\"; s.version = \"0.1.0\"; s.summary = \"x\"; s.authors = [\"x\"]; s.files = Dir[\"lib/**/*.rb\"] }\n")
eval(text) # rubocop:disable Security/Eval
SOURCES.size.times { |s| CALLERS.size.times { |i| abort "Desk#{s} #{i}" unless Object.const_get("Desk#{s}").new.public_send("go_#{i}") == "A" } }
owner = nil
places = text.lines.map { |line| line =~ /^class Desk(\d+)/ ? (owner = [$1.to_i, nil]) : (line =~ /def go_(\d+)/ ? owner = [owner.first, $1.to_i] : owner) }
ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  run = ->(*words) { Open3.capture2e({ "SIGFACTORY_CHECKER" => checker }, "bundle", "exec", "ruby", "-I#{gem}/lib", "#{gem}/exe/sigfactory", *words, chdir: root).first }
  run.call("init") unless File.exist?(File.join(root, "Steepfile"))
  run.call("rbs")
  types = SOURCES.size.times.map { |s| File.read(File.join(root, "sig/sigfactory/desk#{s}.rbs"))[/^  (.*def note: .*|attr_reader note: .*)$/, 1].to_s.sub("?{ (?) -> untyped } ", "") }
  output = run.call("check", "--no-baseline")
  found = output.scan(%r{lib/twice\.rb:(\d+):\d+: \[\w+\] (.*)}).map { |line, words| [places[line.to_i - 1], words] }
  puts "#{checker}: #{found.map(&:first).uniq.size} of #{SOURCES.size * CALLERS.size} callers refused"
  SOURCES.each_key.with_index { |name, s| puts format("  %-21s %-45s %s", name, types[s], CALLERS.keys.each_with_index.filter_map { |c, i| c if found.any? { _1.first == [s, i] } }.join(", ")) }
end
