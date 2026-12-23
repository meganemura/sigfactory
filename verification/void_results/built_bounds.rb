# frozen_string_literal: true

# Reads that the bounds of the void results may leave out: a call of a
# private or protected method, a call whose arguments are counted, and a
# parameter whose callers spell a symbol. The harness is built_reads.rb's.
#
#   SIGFACTORY=<checkout> ruby verification/void_results/built_bounds.rb
require_relative "built_reads"

# The def of shown, the visibility, and the text that reads it.
one = ->(body, params = "", mark = "") { "class Row\n  def shown#{params} = VALUE\n#{mark}#{body.gsub(/^(?=.)/, "  ")}\nend\ndef go = Row.new.go\n" }
drop = "def low\n  shown%s\n  1\nend\n"
name = ->(body, call, params = "") { "class Row\n  def shown#{params} = VALUE\n  def low\n    shown#{"(1)" if params != "" && !params.include?("=")}\n    told(:size)\n    1\n  end\n  def size = 3\n#{body.gsub(/^(?=.)/, "  ")}\nend\ndef go = Row.new.then { |row| #{call} }\n" }
BOUNDS = {
  "protected, on another object" => [one.("def go = higher?(Row.new)\ndef higher?(other) = other.shown\n#{drop % ""}", "", "  protected :shown\n"), false],
  "protected, by the keyword" => ["class Row\n  def go = higher?(Row.new)\n  def higher?(other) = other.shown\n  def low\n    shown\n    1\n  end\n  protected def shown = VALUE\nend\ndef go = Row.new.go\n", false],
  "protected, a safe call" => [one.("def go = higher?(Row.new)\ndef higher?(other) = other&.shown\n#{drop % ""}", "", "  protected :shown\n"), false],
  "private, on self" => [one.("def go = self.shown\n#{drop % ""}", "", "  private :shown\n"), true],
  "private, send" => [one.("def go = Row.new.send(:shown)\n#{drop % ""}", "", "  private :shown\n"), true],
  "private, made public by a list" => [one.("def go = Row.new.shown\n#{drop % ""}", "", "  private :shown\n  public(*private_instance_methods(false))\n"), true],
  "private, made public on the object" => ["class Row\n  def low\n    shown\n    1\n  end\n  private def shown = VALUE\nend\ndef go = Row.new.tap { |row| row.singleton_class.send(:public, *row.private_methods(false)) }.shown\n", true],
  "private, a computed send" => [one.("def go = Row.new.send(%w[own shown].last)\n#{drop % ""}", "", "  private :shown\n"), true],
  "private, a computed __send__ on self" => [one.("def go = self.__send__(\"nwohs\".reverse)\n#{drop % ""}", "", "  private :shown\n"), true],
  "private, a computed try" => [one.("def try(name) = send(name)\ndef go = try(\"nwohs\".reverse)\n#{drop % ""}", "", "  private :shown\n"), true],
  "keywords into a last parameter" => [one.("def go = shown(a: 1)\n#{drop % "(1)"}", "(more)"), false],
  "a splat of keywords into a last parameter" => [one.("def go = shown(**{ a: 1 })\n#{drop % "(1)"}", "(more)"), false],
  "keywords into a last parameter, computed" => [one.("def go = send(\"nwohs\".reverse, a: 1)\n#{drop % "(1)"}", "(more)"), false],
  "a splat of arguments, computed" => [one.("def go = send(\"nwohs\".reverse, *[1, 2])\n#{drop % "(1, 2)"}", "(a, b)"), false],
  "the name in the splat" => [one.("def go = send(*[\"nwohs\".reverse, 1, 2])\n#{drop % "(1, 2)"}", "(a, b)"), false],
  "a splat of nothing" => [one.("def go = send(\"nwohs\".reverse, 1, *[])\n#{drop % "(1)"}", "(a)"), false],
  "a splat of empty keywords" => [one.("def go = send(\"nwohs\".reverse, **{})\n#{drop % ""}"), false],
  "a block argument" => [one.("def go = send(\"nwohs\".reverse, &nil)\n#{drop % ""}"), false],
  "args forwarded" => [one.("def go = pass(\"nwohs\".reverse, 1)\ndef pass(...) = send(...)\n#{drop % "(1)"}", "(a)"), false],
  "args forwarded, anonymous" => [one.("def go = pass(\"nwohs\".reverse, 1)\ndef pass(*) = send(*)\n#{drop % "(1)"}", "(a)"), false],
  "a def by a longer def of the name" => ["class Row\n  def shown(a) = VALUE\n  def low\n    shown(1)\n    1\n  end\n  def go = send(\"nwohs\".reverse, 1)\nend\nclass Till\n  def shown = 1\nend\ndef go = Row.new.go\n", false],
  "a method object, called with one" => [one.("def go = method(\"nwohs\".reverse).call(1)\n#{drop % "(1)"}", "(a)"), false],
  "curry" => [one.("def go = method(\"nwohs\".reverse).to_proc.curry[1]\n#{drop % "(1)"}", "(a)"), false],
  "a parameter, spelled elsewhere" => [name.("def told(name) = send(name)", "row.told(:shown)"), false],
  "a parameter with a suffix" => [name.("def told(name) = send(\"\#{name}wn\")", "row.told(:sho)"), false],
  "a parameter that is changed" => [name.("def told(name)\n  name = \"nwohs\".reverse if name == :other\n  send(name)\nend", "row.told(:other)"), false],
  "a parameter with a default" => [name.("def told(name = \"nwohs\".reverse) = send(name)", "row.told"), false],
  "a parameter reversed" => [name.("def told(name) = send(name.to_s.reverse)", "row.told(:nwohs)"), false],
  "a parameter in a block's shadow" => [name.("def told(name) = [\"nwohs\".reverse].map { |name| send(name) }.first", "row.told(:size)"), false],
  "a parameter from a splat" => [name.("def told(name) = send(name)", "row.told(*[\"nwohs\".reverse])"), false],
  "a parameter from a method object" => [name.("def told(name) = send(name)", "[\"nwohs\".reverse].map(&row.method(:told)).first"), false],
  "a parameter by an alias" => [name.("def told(name) = send(name)\nalias say told", "row.say(\"nwohs\".reverse)"), false],
  "a parameter by a computed send" => [name.("def told(name) = send(name)", "row.public_send(\"dlot\".reverse, \"nwohs\".reverse)"), false],
  "a parameter by super" => [name.("def told(name) = send(name)", "Class.new(Row) { def told(name) = super(\"nwohs\".reverse) }.new.told(:size)"), false],
  "a parameter by implicit super" => [name.("def told(name) = send(name)", "Class.new(Row) { def told(name) = (name = \"nwohs\".reverse; super) }.new.told(:size)"), false],
  "a parameter by a proc" => [name.("def told(name) = send(name)", "row.method(:told).to_proc.call(\"nwohs\".reverse)"), false],
  "a parameter by a multiple write" => [name.("def told(name)\n  name, = [\"nwohs\".reverse]\n  send(name)\nend", "row.told(:size)"), false],
  "a parameter by a pattern" => [name.("def told(name)\n  { a: \"nwohs\".reverse } => { a: name }\n  send(name)\nend", "row.told(:size)"), false],
  "a parameter by a rescue" => [name.("def told(name)\n  Integer(\"x\")\nrescue ArgumentError => name\n  def name.to_str = \"nwohs\".reverse\n  send(name.to_str)\nend", "row.told(:size)"), false],
  "a parameter by a regexp" => [name.("def told(name)\n  /(?<name>\\w+)/ =~ \"shown it\"\n  send(name)\nend", "row.told(:size)"), false],
  "a parameter by a binding" => [name.("def told(name)\n  binding.local_variable_set(:name, \"nwohs\".reverse)\n  send(name)\nend", "row.told(:size)"), false],
  "a String that is changed" => [name.("def told(name)\n  name.replace(\"nwohs\".reverse)\n  send(name)\nend", "row.told(+\"size\")"), false]
}.freeze

# A caller that uses what `go` gives: without one the rule may say that nobody reads `go` either.
USED = "def seen(row) = [row.go, go].size\n"
counts = BOUNDS.select { |key, _| ARGV.empty? || ARGV.include?(key) }.map do |key, (text, hidden)|
  text += USED
  read = answer(text, "7") != answer(text, "nil")
  HIDDEN.replace(hidden ? ["shown"] : [])
  void = Sigfactory::VoidResults.new({ "a.rb" => text }, {}, [], ->(_, _) { false }).dropped(methods_of(text), ->(_, _) { true }).map(&:name)
  verdict = void.include?("shown") ? (read ? "MISS" : "void") : (read ? "read" : "left")
  puts format("%-6s %s%s", verdict, key, answer(text, "7") == "raised" ? " (raised)" : "")
  verdict
end
puts counts.tally.map { |k, v| "#{k} #{v}" }.join(", ")
