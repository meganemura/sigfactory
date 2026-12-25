# frozen_string_literal: true

# A list that a text reads, in ways to run the text beside those of
# evaluated_reads_cases.rb. `@rows` holds [1], and the caller adds a string.
# In the form of bin/probe.
WAYS = {
  "instance_eval, sent" => "send(:instance_eval, \"@rows\")",
  "instance_eval, public_send" => "public_send(:instance_eval, \"@rows\")",
  "instance_eval, a method object" => "method(:instance_eval).call(\"@rows\")",
  "instance_eval, a block of it" => "[\"@rows\"].map(&method(:instance_eval)).first",
  "instance_eval, a symbol's proc" => ":instance_eval.to_proc.call(self, \"@rows\")",
  "instance_eval with a file and a line" => "instance_eval(\"@rows\", __FILE__, __LINE__)",
  "instance_eval, a safe call" => "itself&.instance_eval(\"@rows\")",
  "instance_eval of a name filled in" => "name = \"rows\"\ninstance_eval(\"@\#{name}\")",
  "instance_eval of a sum" => "instance_eval(\"@\" + \"rows\")",
  "instance_eval of a format" => "instance_eval(format(\"@%s\", \"rows\"))",
  "instance_eval of a list joined" => "instance_eval(%w[@ rows].join)",
  "instance_eval of a hash's value" => "instance_eval({ a: \"@rows\" }[:a])",
  "instance_eval of a symbol's text" => "instance_eval(:@rows.to_s)",
  "instance_eval of a frozen text" => "instance_eval(\"@rows\".dup.freeze)",
  "instance_eval of a splat" => "instance_eval(*[\"@rows\"])",
  "instance_eval of a text in a text" => "instance_eval(\"eval('@rows')\")",
  "instance_eval of a get" => "instance_eval(\"instance_variable_get(:@rows)\")",
  "instance_eval of a name in a text" => "instance_eval(\"instance_variable_get('@' + 'rows')\")",
  "instance_eval of a method named" => "instance_eval(\"zrows\")",
  "instance_eval of all variables" => "instance_eval(\"instance_variables.map { |n| instance_variable_get(n) }.first\")",
  "instance_eval of a yield" => "zyield { instance_eval(\"@rows\") }",
  "eval, sent" => "send(:eval, \"@rows\")",
  "eval, a method object" => "method(:eval).call(\"@rows\", binding)",
  "Kernel.eval of a name filled in" => "name = \"rows\"\nKernel.eval(\"@\#{name}\", binding)",
  "eval of a write" => "eval(\"@rows = [1]\")",
  "eval, a local of the text" => "eval(\"rows = @rows\")",
  "binding.eval, sent" => "binding.send(:eval, \"@rows\")",
  "binding.irb's kin" => "binding.then { |at| at.eval(\"@rows\") }",
  "a binding given away" => "zread(binding)",
  "an instruction sequence" => "instance_eval { RubyVM::InstructionSequence.compile(\"->(one) { one.instance_eval('@rows') }\").eval.call(self) }",
  "a proc made by a text" => "instance_exec(&eval(\"proc { @rows }\"))",
  "a lambda made by a text" => "eval(\"-> { @rows }\").call",
  "a method object of a text's def" => "eval(\"def zmade = @rows\")\nzmade",
  "class_eval of a def" => "self.class.class_eval(\"def zmade = @rows\")\nzmade",
  "class_eval of a def, a name filled in" => "%w[rows].each { |name| self.class.class_eval(\"def zmade = @\#{name}\") }\nzmade",
  "class_eval of attr_reader" => "self.class.class_eval(\"attr_reader :rows\")\npublic_send(:rows)",
  "module_eval" => "self.class.module_eval(\"def zmade = @rows\")\nzmade",
  "class_eval of define_method" => "self.class.class_eval(\"define_method(:zmade) { @rows }\")\nzmade",
  "instance_eval of a def" => "instance_eval(\"def zmade = @rows\")\nzmade",
  "singleton_class.class_eval" => "singleton_class.class_eval(\"def zmade = @rows\")\nzmade",
  "ERB" => "@got = nil\nERB.new(\"<% @got = @rows %>\").result(binding)\n@got"
}.freeze
MORE = { "zrows" => "  private def zrows = @rows\n", "zyield" => "  private def zyield = yield\n", "zread" => "  private def zread(at) = at.eval(\"@rows\")\n" }.freeze
CASES = WAYS.map do |name, way|
  lines = way.lines(chomp: true)
  body = [*lines[..-2], "list = #{lines.last}", "list << \"a\""].join("\n").gsub(/^/, "    ")
  more = MORE.filter_map { |word, text| text if way.include?(word) }.join
  [name, "#{"require \"erb\"\n" if name == "ERB"}class Q\n  def initialize = @rows = [1]\n  def go\n#{body}\n  end\n  def last = @rows.last\n#{more}end\n", "q = Q.new; q.go; q.last", "Q#last"]
end + [["right, class_eval of another variable", "class Q\n  def initialize = @rows = [1]\n  def go = self.class.class_eval(\"def zmade = @other\")\n  def last = @rows.last\nend\n", "q = Q.new; q.go; q.last", "Q#last"]]
