# frozen_string_literal: true

# Bodies of a method with one parameter, for the rule that says of some
# parameters that they take any value (AnyValue). Each body is called in Ruby
# with one value of each of ten kinds, and sigfactory is asked whether it
# marks the parameter. A line says WRONG where it is marked and some value
# raises: by a method the value lacks or an argument it does not take, or by
# the body's own `raise`, since then a class could be written there.
#
#   SIGFACTORY=<checkout> ruby forms.rb FOLDER     in sigfactory's bundle
#
# FOLDER is a new one, or a copy of the shop with its database: `try`,
# `presence` and the like are asked only where Active Support is loaded.
require "fileutils"
require "json"
require "open3"
require "time"

FORMS = {
  # Marked, and right.
  "a text" => "\"\#{x}\"", "to_s" => "x.to_s", "to_s, then a call" => "x.to_s.upcase", "nil?" => "x.nil? ? 1 : 2", "a test" => "x ? 1 : 2", "given back" => "x", "== a literal" => "x == 1", "a class test, then a call" => "x.upcase if x.is_a?(String)",
  "a class test, else another" => "x.is_a?(Array) ? x.first : x", "a case" => "case x\nwhen String then x.upcase\nwhen nil then 1\nelse 2\nend", "in a list" => "[x]", "a guard that returns" => "return unless x.is_a?(String)\nx.upcase", "respond_to?" => "x.respond_to?(:a)",
  # An answer that everyone gives, asked with more than everyone takes.
  "to_s with a base" => "x.to_s(16)", "to_s with a format" => "x.to_s(:db)", "inspect with an argument" => "x.inspect(1)", "to_s with keywords" => "x.to_s(a: 1)", "nil? with an argument" => "x.nil?(1)", "frozen? with an argument" => "x.frozen?(1)", "hash with an argument" => "x.hash(1)", "to_s with a splat" => "x.to_s(*[16])", "== with none" => "x.==", "respond_to? with none" => "x.respond_to?",
  "is_a? with a text" => "x.is_a?(\"String\")", "is_a? with a parameter's class" => "x.is_a?(kind)", "instance_of? with a symbol" => "x.instance_of?(:String)", "itself with an argument" => "x.itself(1)", "freeze with an argument" => "x.freeze(1)", "to_s with a block's pass" => "x.to_s(&:a)",
  # The body refuses the other values itself.
  "a guard that raises" => "raise ArgumentError, \"no\" unless x.is_a?(String)\nx.upcase", "a guard that raises, TypeError" => "raise TypeError unless x.is_a?(Integer)\nx + 1", "a guard, fail" => "fail \"no\" if x.nil?\nx.to_s", "a case that raises" => "case x\nwhen String then x.upcase\nwhen Symbol then x\nelse raise ArgumentError, \"no\"\nend", "an if that raises" => "if x.is_a?(String)\n  x.upcase\nelsif x.is_a?(Symbol)\n  x\nelse\n  raise \"no\"\nend",
  "a guard, or raise" => "x.is_a?(String) || raise(\"no\")\nx.upcase", "a guard, and raise" => "!x.is_a?(String) and raise \"no\"\nx.upcase", "a value or raise" => "x || raise(\"no\")", "a guard by the app's method" => "refuse unless x.is_a?(String)\nx.upcase", "a guard by a text" => "raise \"no\" if x.to_s.empty?\nx", "a guard by ==" => "raise \"no\" unless x == :a || x == :b\nx",
  "a guard by respond_to?" => "raise \"no\" unless x.respond_to?(:upcase)\nx", "a guard that throws" => "throw :no unless x.is_a?(String)\nx", "a guard that exits" => "abort_run unless x.is_a?(String)\nx", "a guard by a hash" => "{ \"a\" => 1 }.fetch(x.to_s)", "a number by a text" => "Integer(x.to_s)", "raises for all" => "raise NotImplementedError, \"\#{x}\"",
  # What an answer of the value is asked.
  "try, then a call" => "x.try(:upcase).size", "try, then an operator" => "x.try(:size) + 1", "try, a safe call" => "x.try(:upcase)&.size", "try, then a place" => "x.try(:to_a)[0]", "try, in an argument" => "1 + x.try(:size)", "try, kept" => "y = x.try(:upcase)\ny.size", "try with too many" => "x.try(:upcase, 1, 2, 3)", "try with none" => "x.try", "try a private one" => "x.try(:puts, 1)", "presence, then a call" => "x.presence.size", "presence or" => "x.presence || 1",
  "presence, kept" => "y = x.presence\ny.size", "itself, then a call" => "x.itself.size", "== of a list" => "[x] == [1]", "hash, then a call" => "x.hash.abs", "object_id" => "x.object_id + 1", "inspect" => "x.inspect.size", "a list's to_s" => "[x].to_s", "a list's hash" => "[x].hash", "present?, then a call" => "x.size if x.present?", "blank?, then a call" => "x.blank? ? 1 : x.size", "freeze" => "x.freeze",
  # The class that the checker knows without a test of the value.
  "== then a call" => "x.upcase if x == \"a\"", "nil? then a call" => "x.nil? ? 1 : x.size", "a class test of another" => "x.upcase if kind.is_a?(String)", "a class test, or a call" => "x.is_a?(String) || x.size", "a class test, and not" => "!x.is_a?(String) && x.size", "a class test, two" => "x.size if x.is_a?(String) || x.is_a?(Array)", "a class test, a method it lacks" => "x.size if x.is_a?(Comparable)", "a class test in a block" => "[1].map { x.upcase if x.is_a?(String) }",
  "a class test, then a write in a block" => "[1].each { x = 1 }\nx.upcase if x.is_a?(String)", "a case, two" => "case x\nwhen String, Array then x.size\nend", "a case of a module" => "case x\nwhen Comparable then x.clamp(x, x)\nend", "a case of a module, <" => "case x\nwhen Comparable then x < x\nend", "a class test of a module, each" => "x.is_a?(Enumerable) ? x.first : 1", "a class test, ===" => "String === x ? x.upcase : 1", "a class test, its argument" => "\"a\" + x if x.is_a?(String)", "a class test, a number" => "1 + x if x.is_a?(Numeric)",
  "a class test, < of a number" => "x < 5 if x.is_a?(Numeric)", "a class test, respond_to" => "x.each { 1 } if x.respond_to?(:each)", "a class test by class" => "x.upcase if x.class == String", "a class test, instance_of?" => "x.upcase if x.instance_of?(String)", "a class test, unless" => "unless x.is_a?(String)\n  x.size\nend", "a class test, ternary turned" => "x.is_a?(String) ? 1 : x.size", "a class test, while" => "x = x.first while x.is_a?(Array)\n1",
  # Other forms.
  "a pattern" => "case x\nin { a: } then a\nelse 1\nend", "a pattern, =>" => "x => String\n1", "a multiple write" => "a, b = x\na", "a splat" => "[*x]", "a double splat" => "{ **x }", "a hash's key" => "{ x => 1 }", "a key of a hash" => "{ a: 1 }[x]", "in a list?" => "[1, 2].include?(x)", "a range's end" => "(1..x)", "raise it" => "raise x", "a when" => "case 1\nwhen x then 1\nend", "yielded" => "yield x", "to a method that asks" => "ask(x)", "to a method that does not" => "leave(x)", "to a method that asks after" => "ask_last(1, x)", "to a method with an optional" => "ask_optional(1, x)",
  "to a method with a rest" => "ask_rest(x)", "to a method that refuses" => "refuse_other(x)", "a keyword to a method" => "ask_key(a: x)", "to a method, in a list" => "ask([x])", "to itself" => "x ? 1 : go_again(x)", "a flag's text" => "\"\#{x ? \"a\" : x}\"", "a regexp" => "/\#{x}/", "a symbol" => ":\"\#{x}\"", "< of a literal" => "5 == x", "a constant" => "self.class.const_get(x.to_s)", "a format" => "format(\"%s\", x)", "a join" => "[x].join", "a text, +" => "\"a\" + x.to_s", "a text, <<" => "+\"a\" << x", "a call by its name" => "public_send(x)",
  "a call by its text" => "public_send(x.to_s)", "a lambda" => "-> { x.size }", "a lambda, given back" => "-> { x }", "an instance variable" => "@x = x", "super" => "super(x)", "a rescue" => "begin\n  x.size\nrescue NoMethodError\n  1\nend", "a safe call" => "x&.size", "defined?" => "defined?(x.size)", "an or write" => "x ||= 1\nx", "an or write, then a call" => "x ||= \"\"\nx.size", "a write, then a call" => "x = 1\nx.size", "a write by itself" => "x = x.to_s\nx.size",
  # A refusal in another form, asked after the fix.
  "Kernel.raise" => "Kernel.raise \"no\" unless x.is_a?(String)\n1", "raise by send" => "send(:raise, \"no\") unless x.is_a?(String)\n1", "raise in a block" => "[1].each { raise \"no\" if x.nil? }\n1", "raise in a lambda" => "no = -> { raise \"no\" }\nno.call if x.nil?\n1", "refuse by send" => "send(:refuse) if x.nil?\n1", "refuse by a method object" => "method(:refuse).call if x.nil?\n1",
  "refuse on another" => "Forms.new.refuse_openly if x.nil?\n1", "a call that is not there" => "nowhere if x.nil?\n1", "nil asked for a name" => "nil.nowhere if x.nil?\n1", "a number asked" => "Integer(\"a\") if x.nil?\n1", "a key asked" => "{ a: 1 }.fetch(:b) if x.nil?\n1", "a division" => "1 / (x ? 1 : 0)", "a rescue that raises again" => "begin\n  x.to_s\nensure\n  raise \"no\" if x.nil?\nend", "an else that raises" => "case x\nin String then 1\nend", "a frozen write" => "\"a\".freeze << \"b\" if x.nil?\n1", "a StopIteration" => "[].each.next if x.nil?\n1",
  "try with a value" => "x.try(:+, 1)", "try by a text" => "x.try(\"upcase\")", "try with a block" => "x.try { |one| one.upcase }", "try, tested" => "x.try(:upcase) ? 1 : 2", "try, in a text" => "\"\#{x.try(:upcase)}\""
}.freeze
HELPERS = <<~B
  def refuse = raise(ArgumentError, "no")
  def abort_run = throw(:no)
  def ask(one) = one.size
  def leave(one) = one.to_s
  def ask_last(one, two) = two.size
  def ask_optional(one, two = 1, three) = three.size
  def ask_rest(*all, last) = last.size
  def refuse_openly = raise("no")
  def refuse_other(one)
    raise ArgumentError unless one.is_a?(String)
    one
  end
  def ask_key(a:) = a.size
  def go_again(one) = one ? 1 : 2
B
indent = ->(text, by) { text.gsub(/^(?=.)/, " " * by) }
CODE = "class Forms\n#{indent.(HELPERS, 2)}#{FORMS.each_value.with_index.map { |body, i| "  def go_#{i}(x#{", kind = String" if body.include?("kind")})\n#{indent.(body, 4)}\n  end\n" }.join}end\n".freeze
root = File.expand_path(ARGV.fetch(0))
FileUtils.mkdir_p(%w[lib config].map { File.join(root, _1) })
rails = File.exist?(File.join(root, "bin/rails"))
File.write(File.join(root, rails ? "app/models/forms.rb" : "lib/forms.rb"), CODE)
File.write(File.join(root, "forms.gemspec"), "Gem::Specification.new { _1.name = \"forms\"; _1.version = \"0\"; _1.files = [] }\n") unless rails
File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
FileUtils.rm_rf([File.join(root, "sig/sigfactory"), File.join(root, ".sigfactory")])
checkout = ENV.fetch("SIGFACTORY")
%w[init rbs].each do |command|
  output, status = Open3.capture2e({ "SIGFACTORY_INTERFACES" => "1", "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", command, chdir: root)
  abort output unless status.success? || command == "init"
end
rows = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
found = rows.fetch("interfaces", []).select { _1["parameter"] == "x" }.to_h { [_1["method"], _1] }
class Object
  def try(name = (raise ArgumentError), *rest) = respond_to?(name) ? public_send(name, *rest) : nil
  def blank? = respond_to?(:empty?) ? !!empty? : false
  def present? = !blank?
  def presence = (self if present?)
end
class NilClass
  def try(*) = nil
  def blank? = true
end
eval(CODE) # rubocop:disable Security/Eval
VALUES = [Object.new, nil, true, 1, 1.5, "a", :a, [1], { a: 1 }, String].freeze
counts = Hash.new(0)
FORMS.each_key.with_index do |name, i|
  raised = VALUES.to_h do |value|
    why = begin
      gone = catch(:no) do
        Forms.new.public_send("go_#{i}", value.is_a?(String) ? +value : value) { 1 }
        :ended
      end
      "throw" unless gone == :ended
    rescue Exception => e # rubocop:disable Lint/RescueException
      e.class.name
    end
    [value, why]
  end.compact
  row = found["go_#{i}"]
  kind = row.nil? ? "none" : row["any"] ? "any" : row["reason"].nil? ? "interface" : "untyped"
  verdict = kind == "any" ? (raised.empty? ? "right" : "WRONG") : (raised.empty? ? "missed" : "fine")
  counts[verdict] += 1
  puts format("%-7s %-34s %-10s %s", verdict, name, kind, raised.group_by(&:last).map { |why, all| "#{why} for #{all.size}" }.join(", ")) if verdict == "WRONG" || ENV["ALL"]
end
puts counts
