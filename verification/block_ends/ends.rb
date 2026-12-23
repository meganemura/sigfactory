# frozen_string_literal: true

# A def whose last statement is a call with a block, against the type that
# sigfactory writes for its result. The calls come from Ruby itself: every
# method of the receivers below that RBS declares with a block, with every
# list of arguments below that Ruby takes, and every block. Ruby says what
# each def gives, and RBS's own run-time check says whether the type holds.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 ends.rb FOLDER    # a new folder
#   LOCAL=1 ...     # each call is written to a local, which the def ends with
#   AGAIN=1 ...     # judges the types that FOLDER has
#   CHECKER=steep, BLOCKS=<pattern>, ONLY=<pattern of a method>
require "digest"
require "fileutils"
require "json"
require "open3"
require "rbs"
require "rbs/test"
require "set"
require "timeout"

RECEIVERS = {
  "Array" => ["[1, 2, 3]", "[]", "[nil, 1]", "[[1, :b], [2, :c]]"], "Hash" => ["{ a: 1, b: 2 }", "{}"], "String" => ["\"a b\"", "\"\""], "Integer" => ["3", "0"], "Float" => ["1.5"], "Range" => ["(1..3)", "(1...1)"],
  "Set" => ["Set[1, 2]", "Set[]"], "Enumerator" => ["[1, 2].each", "[].each"], "Enumerator::Lazy" => ["[1, 2].lazy"], "Symbol" => [":a"], "NilClass" => ["nil"], "Proc" => ["proc { 1 }"], "Struct" => ["Struct.new(:a).new(1)"], "MatchData" => ["\"a\".match(/a/)"], "Regexp" => ["/a/"], "Rational" => ["3r"]
}.freeze
SINGLE = { "Array" => "Array", "Hash" => "Hash", "Set" => "Set", "Class" => "Class", "Module" => "Module", "Proc" => "Proc", "Struct" => "Struct", "Enumerator" => "Enumerator", "Thread" => "Thread", "Mutex" => "Mutex.new", "Monitor" => "Monitor.new", "Data" => "Data", "Random" => "Random" }.freeze
ARGUMENTS = ["", "(1)", "(2)", "(0)", "(\"a\")", "(:a)", "(:z)", "(nil)", "([1])", "(1, 2)", "([])", "({ a: 5 })"].freeze
BLOCKS = {
  "a number" => "{ 1 }", "a text" => "{ \"a\" }", "nil" => "{ nil }", "false" => "{ false }", "true" => "{ true }", "its own" => "{ |x| x }", "two" => "{ |x, y| y }", "all" => "{ |*x| x }", "a pair" => "{ |x| [x, 1] }",
  "one of two" => "{ |x| x ? 1 : \"a\" }", "sometimes" => "{ |x| \"a\" if x == 1 }", "text of it" => "{ |x| x.to_s }", "by _1" => "{ [_1, :a] }", "raises" => "{ raise StopIteration }", "empty" => "{ }", "a symbol" => "{ :a }", "a list" => "{ [] }"
}.select { |name, _| ENV["BLOCKS"].nil? || name.match?(ENV["BLOCKS"]) }.freeze
# They never end, end the process, or keep the block for later.
SKIP = %w[cycle trap at_exit fork exit abort sleep gets loop instance_eval instance_exec class_eval module_eval class_exec module_exec eval binding send public_send __send__ method_missing define_method define_singleton_method yield_self freeze step downto upto bsearch object_id finalize].to_set.freeze

root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root) && !ENV["AGAIN"]

loader = RBS::EnvironmentLoader.new
builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)
named = ->(name) { RBS::TypeName.parse("::#{name}") }
blocky = ->(definition) { definition.methods.select { |name, method| !SKIP.include?(name.to_s) && name.match?(/\A[a-z]\w*[?!]?\z/) && method.accessibility == :public && method.method_types.any?(&:block) }.keys }
calls = RECEIVERS.flat_map { |klass, receivers| blocky.(builder.build_instance(named.(klass))).product(receivers).map { |name, on| [klass, name, on] } }
calls += SINGLE.reject { |_, on| on.include?(".") }.flat_map { |klass, on| blocky.(builder.build_singleton(named.(klass))).map { |name| ["#{klass}.", name, on] } }
calls += [["Mutex", :synchronize, "Mutex.new"], ["Kernel", :then, "1"], ["Kernel", :tap, "1"], ["Kernel", :catch, "self"], ["Kernel", :then, "nil"], ["Kernel", :lambda, "self"], ["Kernel", :proc, "self"]]
calls.select! { |_, name, _| name.match?(ENV["ONLY"]) } if ENV["ONLY"]
$stderr.puts "#{calls.size} receivers and methods" if ENV["TELL"]
run = lambda do |code|
  [Timeout.timeout(0.5) { eval(code) }] # rubocop:disable Security/Eval
rescue StandardError, ScriptError, SystemStackError, UncaughtThrowError
  nil
end
# The first list of each length that Ruby takes, for each receiver.
rows = calls.uniq.flat_map do |klass, name, on|
  written = ->(given, text) { "#{on}.#{name}#{given} #{text}".sub("self.", "") }
  lists = ARGUMENTS.select { |given| run.(written.(given, "{ |x| x }")) || run.(written.(given, "{ 1 }")) }.uniq { _1.count(",") + (_1.empty? ? -1 : 0) }
  lists.product(BLOCKS.to_a).filter_map do |given, (block, text)|
    value = run.(written.(given, text)) and [klass, name, given, block, written.(given, text), value.first]
  end
end
$stderr.puts "#{rows.size} defs" if ENV["TELL"]
FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
rows.each_slice(400).with_index do |slice, part|
  defs = slice.each_with_index.map do |row, at|
    body = ENV["LOCAL"] ? "    kept = #{row[4]}\n    kept" : "    #{row[4]}"
    "  def end_#{part}_#{at}\n#{body}\n  end\n"
  end
  File.write(File.join(root, "lib/ends#{part}.rb"), "class Ends#{part}\n#{defs.join}end\n")
end
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
(ENV["AGAIN"] ? [] : %w[init rbs]).each do |command|
  out, = Open3.capture2e({ "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", command, chdir: root)
  warn out.lines.last(3).join if command == "rbs"
end
check = RBS::Test::TypeCheck.new(self_class: Object, instance_class: Object, class_class: Class, builder: builder, sample_size: 100, unchecked_classes: [])
said = Dir[File.join(root, "sig/sigfactory/**/ends*.rbs")].to_h { |path| [path[/ends(\d+)\.rbs/, 1].to_i, File.read(path).scan(/def end_\d+_(\d+): \(\) (?:\?\{ \(\?\) -> untyped \} )?-> (.*)$/).to_h] }
# An enumerator over arguments that its method refuses raises when it is asked.
holds = lambda do |value, type|
  check.value(value, RBS::Parser.parse_type(type)) ? "ok" : "HOLE"
rescue StandardError
  value.is_a?(Enumerator) && type.match?(/\A::Enumerator\b/) ? "ok" : "HOLE"
end
tally = Hash.new(0)
lines = []
wrong = Hash.new { |hash, key| hash[key] = [] }
rows.each_with_index do |(klass, name, _given, block, code, value), at|
  type = said.dig(at / 400, (at % 400).to_s) || "none"
  verdict = if type == "untyped" || type == "none" then type else holds.(value, type) end
  tally[verdict] += 1
  lines << [verdict, code, type].join("\t")
  wrong["#{klass}##{name}"] << [block, code, type, value.inspect[0, 40]] if verdict == "HOLE"
end
wrong.each { |name, found| puts "HOLE #{name.ljust(28)} #{found.size.to_s.rjust(4)}  #{found.first(3).map { |_, code, type, value| "`#{code}` #{type} gives #{value}" }.join("; ")}"[0, 330] }
File.write(File.join(root, "rows.tsv"), "#{lines.join("\n")}\n")
puts "#{rows.size} defs: #{tally.map { |verdict, count| "#{count} #{verdict}" }.join(", ")}"
