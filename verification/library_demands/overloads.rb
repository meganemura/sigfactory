# frozen_string_literal: true

# Does the result of a call change when an untyped argument gets the type of
# its place? Writes random overload sets with one call each, and has Steep
# check the calls with the argument untyped and with the type T.
#
#   bundle exec ruby verification/library_demands/overloads.rb DIR SEED [mixed]
#
# Every overload gives the place the same T, unless "mixed" is given: the
# control, where the answers must differ.
require "fileutils"
require "open3"

COUNT = 300
TYPES = %w[String Integer Symbol String? (String|Integer) Array[Integer]].freeze
RESULTS = %w[String Integer Symbol Float nil bool].freeze
VALUES = ["\"a\"", "1", ":a", "nil", "u"].freeze

dir, seed, mixed = ARGV
srand(Integer(seed))

signatures = +"class Lib\n"
uses = { "untyped" => +"class Use\n", "typed" => +"class Use\n" }
code = +"class Use\n"
COUNT.times do |i|
  type = TYPES.sample
  keyword = rand < 0.4
  led = rand < 0.3
  overloads = Array.new(rand(2..4)) do
    place = mixed ? TYPES.sample : type
    lead = led ? "#{TYPES.sample}, " : ""
    block = ["", " ?{ () -> void }", " { (Integer) -> String }"].sample
    rest = [", #{TYPES.sample}", ", ?#{TYPES.sample}", ", *#{TYPES.sample}", ""].sample
    rest = [", b: #{TYPES.sample}", ", ?b: #{TYPES.sample}", ""].sample if keyword
    "(#{lead}#{"#{"?" if rand < 0.5}a: " if keyword}#{place}#{rest})#{block} -> #{RESULTS.sample}"
  end
  signatures << "  def self.m#{i}: #{overloads.join(" | ")}\n"
  uses["untyped"] << "  def f#{i}: (untyped x, untyped u) -> void\n"
  uses["typed"] << "  def f#{i}: (#{type} x, untyped u) -> void\n"
  lead = led ? "#{VALUES.sample}, " : ""
  rest = rand < 0.6 ? ", #{"b: " if keyword}#{VALUES.sample}" : ""
  block = ["", " { 1 }", " { |n| n.to_s }"].sample
  # `nope` makes the checker print the type of the result.
  code << "  def f#{i}(x, u)\n    r = Lib.m#{i}(#{lead}#{"a: " if keyword}x#{rest})#{block}\n    r.nope\n  end\n"
end

answers = uses.map do |kind, use|
  Thread.new do
    root = File.join(dir, kind)
    FileUtils.mkdir_p([File.join(root, "sig"), File.join(root, "lib")])
    File.write(File.join(root, "sig/a.rbs"), "#{signatures}end\n#{use}end\n")
    File.write(File.join(root, "lib/a.rb"), "#{code}end\n")
    File.write(File.join(root, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
    out, = Open3.capture2("steep", "check", "--severity-level=hint", "--format=code", "-j1", chdir: root, err: File::NULL)
    out.lines.grep(/\Alib/)
  end
end.map(&:value)
raise "Steep reported nothing" if answers.any?(&:empty?)

differ = (answers[0] - answers[1]).size + (answers[1] - answers[0]).size
puts "seed #{seed}#{" (mixed)" if mixed}: #{COUNT} calls, #{answers.map(&:size).join(" and ")} lines, #{differ} differ"
