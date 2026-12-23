# frozen_string_literal: true

# A call on a value that may be nil, against the same call on the value
# alone. Where nil cannot answer the name, both give the same where they
# return, so the types have to be the same, or the first untyped. The calls
# come from Ruby itself: every public method that RBS declares on the
# receivers below, with every list of arguments below that Ruby takes, each
# also with arguments whose type nobody knows, with and without a block.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 same_type.rb FOLDER    # a new folder
#   CHECKER=steep, CLASSES=Array,Hash (all of them in one folder take long), ONLY=<pattern of a method>, AGAIN=1 (judges the types FOLDER has)
require "fileutils"
require "open3"
require "rbs"
require "rbs/test"
require "set"
require "timeout"

RECEIVERS = {
  "Array" => "[1, 2, 3]", "Hash" => "{ a: 1, b: 2 }", "String" => "\"a b\"", "Integer" => "3", "Float" => "1.5", "Range" => "(1..3)", "Set" => "Set[1, 2]", "Enumerator" => "[1, 2].each", "Symbol" => ":a",
  "Proc" => "proc { 1 }", "MatchData" => "\"a\".match(/a/)", "Regexp" => "/a/", "Rational" => "3r", "Complex" => "2i", "Time" => "Time.at(0)", "Method" => "1.method(:+)", "Struct" => "Struct.new(:a).new(1)",
  "Thread" => "Thread.new { 1 }", "Random" => "Random.new(1)", "Exception" => "RuntimeError.new(\"a\")", "Module" => "Comparable", "Class" => "String", "Encoding" => "Encoding::UTF_8", "Dir" => "Dir.new(\"/\")"
}.freeze
ARGUMENTS = [[], %w[1], %w["a"], %w[:a], %w[nil], ["[1]"], ["{ a: 5 }"], ["1..2"], %w[/a/], %w[String], %w[1 2], %w["a" "b"], %w[/a/ "b"], ["1", "\"a\""], ["[1]", "[2]"], ["chomp: true"], ["half: :up"], ["1", "half: :up"], ["by: 1"], ["exception: false"]].freeze
BLOCKS = ["", " { 1 }", " { |x| x }"].freeze
SKIP = %w[cycle fork exit abort sleep loop instance_eval instance_exec class_eval module_eval class_exec module_exec eval binding send public_send __send__ define_method define_singleton_method step downto upto kill exit terminate stop raise wakeup run remove_method undef_method remove_class_variable const_set class_variable_set remove_const module_function private public alias_method attr attr_accessor attr_reader attr_writer append_features prepend_features extend_object include prepend extend autoload set_trace_func add_trace_func refine using private_class_method public_class_method private_constant deprecate_constant remove_instance_variable instance_variable_set chdir close new allocate].to_set.freeze
BY_NAME = %w[inject reduce method public_method singleton_method instance_method public_instance_method const_get to_proc const_missing instance_variable_get class_variable_get].to_set.freeze

root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root) && !ENV["AGAIN"]

builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
run = lambda do |code|
  [Timeout.timeout(0.5) { eval(code) }] # rubocop:disable Security/Eval
rescue StandardError, ScriptError, SystemStackError, UncaughtThrowError
  nil
end
loose = ->(argument) { "Marshal.load(Marshal.dump(#{argument}))" }
answers = NilClass.public_instance_methods.to_set
rows = RECEIVERS.select { |klass, _| ENV["CLASSES"].nil? || ENV["CLASSES"].split(",").include?(klass) }.flat_map do |klass, on|
  methods = builder.build_instance(RBS::TypeName.parse("::#{klass}")).methods
  names = methods.select { |name, method| method.accessibility == :public && name.match?(/\A[a-z]\w*[?!]?\z/) && !answers.include?(name) && !SKIP.include?(name.to_s) }.keys
  names.select! { _1.match?(ENV["ONLY"]) } if ENV["ONLY"]
  names.product(ARGUMENTS, BLOCKS).flat_map do |name, given, block|
    next [] if !block.empty? && !given.empty? && methods.fetch(name).method_types.none?(&:block)

    known = given.empty? ? "" : "(#{given.join(", ")})"
    value = run.("#{on}.#{name}#{known}#{block}") or next []
    lists = [known]
    # A name that is not known may be any method's, so it takes every type away.
    lists << "(#{given.map { |each| each.match?(%r{\A[/S]|\w: }) ? each : loose.(each) }.join(", ")})" if given.any? { !_1.match?(%r{\A[/S]|\w: }) } && !BY_NAME.include?(name.to_s)
    lists.map { |list| ["#{klass}##{name}", on, "#{name}#{list}#{block}", value.first] }
  end
end
$stderr.puts "#{rows.size} calls"
FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
File.write(File.join(root, "a.gemspec"), "Gem::Specification.new { _1.name = \"a\"; _1.version = \"0\"; _1.files = [] }\n")
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
tool = ENV.fetch("SIGFACTORY")
command = lambda do |name|
  out, = Open3.capture2e({ "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", name, chdir: root)
  out
end
# Ahead of the calls, since it writes the types of what is there once itself.
command.("init") unless ENV["AGAIN"]
rows.each_slice(250).with_index do |slice, part|
  defs = slice.each_with_index.map do |(_, on, call), at|
    ["  def sure_#{part}_#{at}\n    one = #{on}\n    kept = one.#{call}\n    kept\n  end\n",
     "  def maybe_#{part}_#{at}\n    one = rand < 2 ? #{on} : nil\n    kept = one.#{call}\n    kept\n  end\n"].join
  end
  File.write(File.join(root, "lib/calls#{part}.rb"), "class Calls#{part}\n#{defs.join}end\n")
end
unless ENV["AGAIN"]
  command.("rbs")
  puts command.("untyped").lines.first(3).map { _1[0, 300] }
end
check = RBS::Test::TypeCheck.new(self_class: Object, instance_class: Object, class_class: Class, builder: builder, sample_size: 100, unchecked_classes: [])
said = Dir[File.join(root, "sig/sigfactory/**/calls*.rbs")].to_h { |path| [path[/calls(\d+)\.rbs/, 1].to_i, File.read(path).scan(/def (sure|maybe)_\d+_(\d+): \(\) (?:\?\{ \(\?\) -> untyped \} )?-> (.*)$/).to_h { |kind, at, type| [[kind, at.to_i], type] }] }
holds = lambda do |value, type|
  check.value(value, RBS::Parser.parse_type(type))
rescue StandardError
  nil
end
tally = Hash.new(0)
rows.each_with_index do |(name, _on, call, value), at|
  sure, maybe = %w[sure maybe].map { said.dig(at / 250, [_1, at % 250]) || "none" }
  verdict = if maybe == "none" || sure == "none" then "none"
            elsif maybe == "untyped" then sure == "untyped" ? "both untyped" : "untyped for nil"
            elsif sure == maybe then "same"
            else holds.(value, maybe) ? "OTHER" : "HOLE"
            end
  tally[verdict] += 1
  puts "#{verdict} #{name} `#{call}` #{sure} | #{maybe} gives #{value.inspect[0, 40]}"[0, 300] if %w[OTHER HOLE].include?(verdict)
end
puts "#{rows.size} calls: #{tally.map { |verdict, count| "#{count} #{verdict}" }.join(", ")}"
