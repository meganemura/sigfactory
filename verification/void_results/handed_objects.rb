# frozen_string_literal: true

# Which names does Ruby itself, or its library, call on an object it is handed
# and read the value of? Each line of LINES hands an object to the library. It
# is checked twice, with every method of the object's class declared void and
# untyped, and what the first says more is printed.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby handed_objects.rb steep|scarp
require "fileutils"
require "open3"
require "tmpdir"
NAMES = %w[write close read call to_proc to_ary to_str to_hash to_s <=> coerce to_path to_a << puts succ deconstruct to_int readpartial rand === format dump load].freeze
LINES = { "stdout" => "$stdout = q", "stderr" => "$stderr = q", "copy_stream" => "IO.copy_stream(\"a\", q)", "copy from" => "IO.copy_stream(q, \"a\")", "Logger" => "Logger.new(q)", "zip" => "[1].zip(q)", "concat" => "[1].concat(q)", "block" => "[1].map(&q)", "splat" => "[*q]", "double splat" => "p(**q)", "each_entry" => "[1].flat_map { q }", "sort" => "[q].sort", "max" => "[q, q].max", "join" => "[q].join", "File" => "File.read(q)", "File.join" => "File.join(q)", "open" => "File.open(q) { 1 }", "plus" => "\"a\" + q", "int" => "[1][q]", "range" => "(q..q).to_a", "Integer" => "Integer(q)", "String" => "String(q)", "Array" => "Array(q)", "Hash" => "Hash(q)", "sum" => "1 + q", "shuffle" => "[1].shuffle(random: q)", "write_to" => "StringIO.new.write(q)", "puts" => "puts(q)", "interpolated" => "\"\#{q}\"", "case" => "case 1 when q then 1 end", "grep" => "[1].grep(q)", "Enumerator" => "Enumerator.new { |y| y << q }", "PP" => "p(q)", "any?" => "[1].any?(q)", "to_set" => "Set.new(q)", "Set#|" => "Set.new | q", "marshal" => "Marshal.dump(1, q)", "marshal load" => "Marshal.load(q)", "multiple" => "a, b = q\na", "for" => "for a in q do 1 end", "raise" => "raise q", "warn" => "warn(q)", "gsub" => "\"a\".gsub(\"a\", q)", "exec" => "system(q)", "Time" => "Time.at(q)", "json" => "JSON.generate(q)", "erb" => "ERB.new(q)", "in" => "q => [a]\na", "Comparable" => "q.clamp(q, q)" }.freeze
says = lambda do |type, checker|
  Dir.mktmpdir do |dir|
    FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/sig"])
    File.write("#{dir}/Steepfile", "target :app do\n  signature \"sig\"\n  check \"lib\"\n  library \"logger\", \"json\", \"erb\"\nend\n")
    text = +"class Q\n"; place = {}
    sig = +"class W\n  include Comparable\n#{NAMES.map { |name| "  def #{name}: (*untyped) -> #{type}\n" }.join}  def each: () { (untyped) -> untyped } -> #{type}\nend\nclass Q\n  @a: untyped\n"
    LINES.each_with_index { |(n, b), i| f = text.lines.size + 1; text << "def m#{i}(q)\n#{b}\nend\n"; (f..text.lines.size).each { place[_1] = n }; sig << "  def m#{i}: (W q) -> untyped\n" }
    File.write("#{dir}/lib/q.rb", "#{text}end\n"); File.write("#{dir}/sig/q.rbs", "#{sig}end\n")
    out, = Open3.capture2e("bundle", "exec", checker, "check", "--severity-level=hint", chdir: dir)
    abort out unless out.include?("lib/q.rb")
    out.scan(%r{^lib/q\.rb:(\d+):\d+: \[(\w+)\] (.*)$}).group_by { place[_1[0].to_i] }.transform_values { |r| r.map { _1.drop(1).join(" ") }.uniq }
  end
end
checker = ARGV.fetch(0)
void, untyped = %w[void untyped].map { |type| Thread.new { says.(type, checker) } }.map(&:value)
LINES.each_key do |name|
  more = void.fetch(name, []) - untyped.fetch(name, [])
  puts "#{name.ljust(14)} #{more.first.to_s[0, 170]}" if more.any?
end
