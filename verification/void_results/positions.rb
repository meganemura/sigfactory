# frozen_string_literal: true

# Where may a call of a `-> void` method stand without a word of the checker?
# Each body is checked twice, with the method declared void and untyped, and
# what the first says more is printed. DROPPED holds the places that the rule
# calls dropped, READ the ones that it calls reads.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby positions.rb steep|scarp
require "fileutils"
require "open3"
require "tmpdir"

DROPPED = {
  "a statement" => "V\n1", "last of a void def" => "V", "return" => "return V", "return with a test" => "return V if x\n1", "return with and" => "V\nreturn", "safe call" => "x&.itself\nself&.V\n1",
  "if" => "if x\n  V\nend\n1", "if at the end" => "if x\n  V\nend", "if with else" => "if x\n  V\nelse\n  1\nend", "else" => "if x\n  1\nelse\n  V\nend", "elsif" => "if x\n  1\nelsif self\n  V\nend", "both" => "if x\n  V\nelse\n  V\nend",
  "modifier" => "V if x", "unless" => "V unless x", "ternary" => "x ? V : V", "ternary with a value" => "x ? V : 1", "case" => "case x\nwhen 1 then V\nwhen 2 then V\nend", "case with a value" => "case x\nwhen 1 then V\nelse 3\nend", "case in" => "case x\nin Integer then V\nin _ then V\nend",
  "while" => "while x\n  V\nend", "until" => "V until x", "begin while" => "begin\n  V\nend while x", "for" => "for a in [1]\n  V\nend", "begin" => "begin\n  V\nend", "rescue" => "begin\n  V\nrescue StandardError\n  V\nend", "rescue with a value" => "begin\n  V\nrescue StandardError\n  nil\nend",
  "rescue in a def" => "V\nrescue StandardError\n  nil", "rescue else" => "begin\n  1\nrescue StandardError\n  2\nelse\n  V\nend", "ensure" => "begin\n  1\nensure\n  V\nend", "rescue modifier" => "V rescue nil", "parentheses" => "(V)", "two in parentheses" => "(V; 1).to_s", "with a block" => "V { 1 }", "with arguments" => "V(1, a: 2)",
  "retry" => "begin\n  V\nrescue StandardError\n  retry if x\nend",
}.freeze
READ = {
  "test" => "1 if V", "test at the end" => "if V then 1 else 2 end", "unless test" => "return unless V\n1", "and" => "V and return\n1", "and right" => "x && V", "or" => "x || V", "or left" => "V || x", "not" => "!V", "argument" => "p(V)", "receiver" => "V.to_s", "local" => "a = V\na", "local, read" => "a = V\na.to_s", "ivar" => "@a = V", "memo" => "@a ||= V",
  "interpolation" => "\"\#{V}\"", "list" => "[V]", "hash" => "{ a: V }", "each's block" => "[1].each { V }", "map's block" => "[1].map { V }", "tap's block" => "tap { V }", "times" => "2.times { V }", "loop" => "loop { V }", "lambda" => "-> { V }", "proc called" => "-> { V }.call", "case subject" => "case V\nwhen 1 then 2\nend",
  "while test" => "while V do 1 end", "splat" => "[*V]", "equal" => "V == 1", "nil?" => "V.nil?", "safe receiver" => "V&.to_s", "yield" => "yield V", "transaction-like block" => "hold { V }", "then" => "V.then { 1 }", "multiple" => "a, b = V\nb", "pattern" => "V => a\na", "in" => "V in Integer", "return two" => "return V, 1", "define_method" => "define_singleton_method(:q) { V }", "begin value" => "a = begin; V; end\na", "if value" => "a = if x then V else 1 end\na", "if value, read" => "a = if x then V else 1 end\na.to_s",
}.freeze

checker = ARGV.fetch(0)
STEEPFILE = "D = Steep::Diagnostic\ntarget :app do\n  signature \"sig\"\n  check \"lib\"\n  configure_code_diagnostics(D::Ruby.default)\nend\n"
says = lambda do |type|
  Dir.mktmpdir do |dir|
    FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig"])
    File.write("#{dir}/Steepfile", STEEPFILE)
    text = +"class Q\n"
    sig = +"class Q\n  @a: untyped\n  def hold: () { () -> untyped } -> untyped\n  def v: (*untyped, **untyped) ?{ () -> untyped } -> #{type}\n"
    place = {}
    DROPPED.merge(READ).each_with_index do |(name, body), index|
      from = text.lines.size + 1
      text << "def m#{index}(x)\n#{body.gsub("V", "v").gsub("\\\#{", "\#{")}\nend\n"
      (from..text.lines.size).each { place[_1] = name }
      sig << "  def m#{index}: (untyped x) ?{ (untyped) -> untyped } -> #{DROPPED.key?(name) ? "void" : "untyped"}\n"
    end
    File.write("#{dir}/lib/q.rb", "#{text}end\n")
    File.write("#{dir}/sig/q.rbs", "#{sig}end\n")
    out, = Open3.capture2e("bundle", "exec", checker, "check", *(checker == "steep" ? ["--severity-level=hint", "-j1"] : ["--severity-level=hint"]), chdir: dir)
    abort out unless out.include?("lib/q.rb") || out.match?(/No type error|no type error/i)
    out.scan(%r{^lib/q\.rb:(\d+):\d+: \[(\w+)\] (.*)$}).group_by { place[_1[0].to_i] }.transform_values { |rows| rows.map { _1.drop(1).join(" ") }.uniq }
  end
end
void, untyped = %w[void untyped].map { |type| Thread.new { says.(type) } }.map(&:value)
{ "dropped" => DROPPED, "read" => READ }.each do |kind, places|
  puts "== #{kind}"
  places.each_key do |name|
    more = void.fetch(name, []) - untyped.fetch(name, [])
    puts "#{more.empty? ? "quiet" : "SAYS "} #{name.ljust(26)} #{more.first.to_s[0, 150]}"
  end
end
