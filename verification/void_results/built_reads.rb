# frozen_string_literal: true

# Texts where some code reads what `shown` gives, against the reader of the
# void results (lib/sigfactory/void_results.rb). Ruby is the judge: each
# text runs twice, with two values, and `go` gives another answer where the
# value was read. A text that Ruby reads and the reader calls void is a MISS.
#
#   SIGFACTORY=<checkout> ruby verification/void_results/built_reads.rb
$LOAD_PATH.unshift File.join(ENV.fetch("SIGFACTORY", File.join(__dir__, "../..")), "lib")
require "prism"; require "set"; require "sigfactory/void_results"

# Every text has the class Row with shown, and one call that drops its
# value, since a method that nobody names is left alone.
ROW = "class Row\n  def shown = VALUE\n  def drop\n    shown\n    1\n  end\nend\n"
FORMS = {
  "control, dropped" => "def go = Row.new.drop",
  "control, read" => "def go = Row.new.shown",
  "lambda with a return" => "class Row\n  def hold\n    work = lambda { return shown }\n    @kept = work.call\n    nil\n  end\n  def kept = @kept\n  def go = (hold; kept)\nend\ndef go = Row.new.go",
  "define_method with a return, in a def" => "class Row\n  def make\n    self.class.define_method(:told) { return shown }\n    nil\n  end\n  def go\n    make\n    told\n  end\nend\ndef go = Row.new.go",
  "define_singleton_method with a return" => "class Row\n  def make\n    define_singleton_method(:told) { return shown }\n    nil\n  end\n  def go\n    make\n    told\n  end\nend\ndef go = Row.new.go",
  "proc with a return" => "class Row\n  def hold\n    [1].each { return shown }\n    nil\n  end\nend\ndef go = Row.new.hold",
  "a block that becomes a method" => "class Row\n  def self.told(name, &work) = define_method(name, &work)\n  told(:told_it) { shown }\nend\ndef go = Row.new.told_it",
  "def handed to a macro" => "class Row\n  def self.expose(name) = define_method(:told) { send(name) }\n  expose def shown = VALUE\nend\ndef go = Row.new.told",
  "def handed to memoize" => "module Memo\n  def memoize(name)\n    old = instance_method(name)\n    define_method(name) { @memo ||= old.bind_call(self) }\n    define_method(:memo) { @memo }\n  end\nend\nclass Row\n  extend Memo\n  memoize def shown = VALUE\nend\ndef go = Row.new.tap(&:drop).memo",
  "class_eval with a value in the text" => "class Row\n  %w[told].each { |name| class_eval \"def \#{name} = shown.to_s\" }\nend\ndef go = Row.new.told",
  "class_eval of a heredoc" => "class Row\n  %w[told].each do |name|\n    class_eval <<~RUBY, __FILE__, __LINE__\n      def \#{name}\n        shown.to_s\n      end\n    RUBY\n  end\nend\ndef go = Row.new.told",
  "class_eval of a plain heredoc" => "class Row\n  class_eval <<~RUBY\n    def told = shown.to_s\n  RUBY\nend\ndef go = Row.new.told",
  "instance_eval of a text in a variable" => "CODE = \"shown.to_s\"\ndef go = Row.new.instance_eval(CODE)",
  "eval of a joined text" => "def go = Row.new.instance_eval(\"sho\" + \"wn\")",
  "eval of a list" => "def go = Row.new.instance_eval([\"x = shown\", \"x\"].join(\"\\n\"))",
  "binding eval" => "class Row\n  def scope = binding\nend\ndef go = Row.new.scope.eval(\"shown\")",
  "ERB" => "require \"erb\"\nclass Row\n  def page = ERB.new(\"a <%= shown %>\").result(binding)\nend\ndef go = Row.new.page",
  "alias of a composed name, in a def" => "class Row\n  def self.expose(kind) = alias_method(:told, \"sho\#{kind}\")\n  expose(\"wn\")\nend\ndef go = Row.new.told",
  "alias of a composed name" => "class Row\n  kind = \"wn\"\n  alias_method :told, \"sho\#{kind}\"\nend\ndef go = Row.new.told",
  "alias" => "class Row\n  alias told shown\nend\ndef go = Row.new.told",
  "send of a composed name" => "class Row\n  def told(kind) = send(\"sho\#{kind}\")\nend\ndef go = Row.new.told(\"wn\")",
  "send of a joined name" => "class Row\n  def told(kind) = send(\"sho\" + kind)\nend\ndef go = Row.new.told(\"wn\")",
  "send of a joined name, outside" => "def go(kind = \"wn\") = Row.new.send(\"sho\" + kind)",
  "public_send of a joined name, outside" => "KIND = \"wn\"\ndef go = Row.new.public_send(\"sho\" + KIND)",
  "map by a composed symbol" => "def go(kind = \"wn\") = [Row.new].map(&:\"sho\#{kind}\").first",
  "map by a joined symbol" => "def go(kind = \"wn\") = [Row.new].map(&(\"sho\" + kind).to_sym).first",
  "inject by a joined name" => "class Row\n  def told(all, name) = all.then { public_send(name) }\nend\ndef go = Row.new.told(1, \"SHOWN\".downcase)",
  "method object by a joined name" => "def go = Row.new.method(\"sho\" + \"wn\").call",
  "instance_method unbound" => "def go = Row.instance_method(\"sho\" + \"wn\").bind_call(Row.new)",
  "every public method" => "def go = Row.instance_methods(false).sort.map { |name| Row.new.public_send(name) }.last",
  "every method on self" => "class Row\n  def told = self.class.instance_methods(false).grep(/\\Ash/).map { send(_1) }\nend\ndef go = Row.new.told",
  "methods grep" => "class Row\n  def told = methods(false).size + public_methods(false).grep(/\\Ash/).map { |name| public_send(name) }.join.size\nend\ndef go = Row.new.told",
  "super in a child" => "class Leaf < Row\n  def shown = super.to_s\nend\ndef go = Leaf.new.shown.size",
  "super in define_method, in a def" => "class Leaf < Row\n  def self.make = define_method(:shown) { x = super(); $seen = x; nil }\n  make\nend\ndef go\n  Leaf.new.shown\n  $seen\nend",
  "super in define_singleton_method" => "class Row\n  def wrap\n    define_singleton_method(:shown) { $seen = super() }\n    nil\n  end\nend\ndef go\n  row = Row.new\n  row.wrap\n  row.shown\n  $seen\nend",
  "super in a prepended module" => "module Loud\n  def shown\n    $seen = super\n    nil\n  end\nend\nRow.prepend(Loud)\ndef go\n  Row.new.shown\n  $seen\nend",
  "super given on" => "class Leaf < Row\n  def shown = super\nend\nclass Low < Leaf\n  def shown\n    $seen = super\n    nil\n  end\nend\ndef go\n  Low.new.shown\n  $seen\nend",
  "Class.new with super" => "LEAF = Class.new(Row) do\n  def shown\n    $seen = super\n    nil\n  end\nend\ndef go\n  LEAF.new.shown\n  $seen\nend",
  "delegator" => "require \"forwardable\"\nclass Held\n  extend Forwardable\n  def_delegator :row, :shown, :told\n  def row = Row.new\nend\ndef go = Held.new.told",
  "SimpleDelegator" => "require \"delegate\"\nclass Held < SimpleDelegator\n  def told = __getobj__.shown.to_s\nend\ndef go = Held.new(Row.new).told",
  "method_missing hands on" => "class Held\n  def method_missing(name, *) = Row.new.public_send(name.to_s.delete_prefix(\"my_\"))\n  def respond_to_missing?(*) = true\nend\ndef go = Held.new.my_shown",
  "a memo" => "class Row\n  def told = @told ||= shown\nend\ndef go = Row.new.told",
  "a hash of a name" => "class Row\n  def told = { shown: }\nend\ndef go = Row.new.told",
  "and" => "class Row\n  def told\n    shown && ($seen = 1)\n    nil\n  end\nend\ndef go\n  $seen = nil\n  Row.new.told\n  $seen\nend",
  "a condition" => "class Row\n  def told\n    if shown then $seen = 1 end\n    nil\n  end\nend\ndef go\n  $seen = nil\n  Row.new.told\n  $seen\nend",
  "a modifier" => "class Row\n  def told\n    $seen = 1 while shown && $seen.nil?\n    nil\n  end\nend\ndef go\n  $seen = nil\n  Row.new.told\n  $seen\nend",
  "a rescue modifier" => "class Row\n  def told = (shown rescue 1)\nend\ndef go = Row.new.told",
  "a rescue" => "class Row\n  def told\n    raise \"a\"\n  rescue\n    shown\n  end\nend\ndef go = Row.new.told",
  "an ensure with a return" => "class Row\n  def told\n    1\n  ensure\n    return shown\n  end\nend\ndef go = Row.new.told",
  "a rescue with an else" => "class Row\n  def told\n    1\n  rescue\n    2\n  else\n    shown\n  end\nend\ndef go = Row.new.told",
  "a case" => "class Row\n  def told(kind = 1)\n    case kind when 1 then shown else 2 end\n  end\nend\ndef go = Row.new.told",
  "a case in" => "class Row\n  def told(kind = 1)\n    case kind\n    in 1 then shown\n    end\n  end\nend\ndef go = Row.new.told",
  "a guard" => "class Row\n  def told(kind = 1)\n    case kind\n    in 1 if shown then 1\n    else 2\n    end\n  end\nend\ndef go = Row.new.told",
  "a loop with a break" => "class Row\n  def told = loop { break shown }\nend\ndef go = Row.new.told",
  "a while with a break" => "class Row\n  def told = (while true do break shown end)\nend\ndef go = Row.new.told",
  "next" => "class Row\n  def told = [1].map { next shown }\nend\ndef go = Row.new.told",
  "tap" => "class Row\n  def told = tap { $seen = shown }\nend\ndef go\n  Row.new.told\n  $seen\nend",
  "self.then" => "class Row\n  def told = self.then { shown }\nend\ndef go = Row.new.told",
  "a parameter's default" => "class Row\n  def told(value = shown) = value\nend\ndef go = Row.new.told",
  "a safe call" => "def go = Row.new&.shown",
  "an op write" => "class Row\n  attr_writer :shown\n  def told = (self.shown ||= 1)\nend\ndef go = Row.new.told",
  "a multiple write" => "class Row\n  def told = (a, b = shown, 1; a)\nend\ndef go = Row.new.told",
  "a splat" => "class Row\n  def told = [*shown]\nend\ndef go = Row.new.told",
  "a ring that one reads" => "class Row\n  def one(n = 2) = n.zero? ? shown : two(n - 1)\n  def two(n) = one(n)\nend\ndef go = Row.new.two(1)",
  "two defs on a line" => "class Row; def told = shown; def left = (left2; 1); def left2 = 1; end\ndef go = Row.new.told",
  "a def in a def" => "class Row\n  def outer\n    def told = shown\n    nil\n  end\nend\ndef go\n  Row.new.outer\n  Row.new.told\nend",
  "a def on an object" => "ROW1 = Row.new\ndef ROW1.told = shown\ndef go = ROW1.told",
  "a constant's block" => "Told = Struct.new(:row) do\n  def told = row.shown\nend\ndef go = Told.new(Row.new).told",
  "yield of a def" => "class Row\n  def each_shown\n    yield shown\n    nil\n  end\nend\ndef go\n  Row.new.each_shown { |value| $seen = value }\n  $seen\nend",
  "the end of a program" => "$seen = TOPLEVEL_BINDING.eval(\"Row.new.shown\")\ndef go = $seen",
  "Object#method in a hash" => "class Row\n  def told = { a: method(:shown) }[:a].call\nend\ndef go = Row.new.told",
  "Symbol in a list" => "class Row\n  NAMES = %i[shown]\n  def told = NAMES.map { public_send(_1) }\nend\ndef go = Row.new.told",
  "trace of a return" => "def go\n  seen = nil\n  TracePoint.new(:return) { |t| seen = t.return_value if t.method_id == :shown }.enable { Row.new.drop }\n  seen\nend",
}.freeze

# Whether a method is private or protected, as the booted app says. HIDDEN
# names the ones that are in the text being read.
HIDDEN = [] #: Array[String]

def asked(**given)
  kind = Sigfactory::VoidResults::Asked
  kind.new(**given.slice(*kind.members))
end

def methods_of(text)
  found = []
  walk = lambda do |node, owner|
    case node
    when Prism::ClassNode, Prism::ModuleNode then node.body&.compact_child_nodes&.each { walk.call(_1, "::#{node.constant_path.slice}") }
    when Prism::DefNode
      found << [owner || "::Object", node.name.to_s, node.location.start_line]
      node.compact_child_nodes.each { walk.call(_1, owner) }
    else node.compact_child_nodes.each { walk.call(_1, owner) }
    end
  end
  walk.call(Prism.parse(text).value, nil)
  found.group_by { _1.first(2) }.map { |(owner, name), rows| asked(owner:, name:, singleton: false, places: rows.map { ["a.rb", _1.last] }, hidden: HIDDEN.include?(name), action: false, arounds: []) }
end

def answer(text, value)
  reader, writer = IO.pipe
  pid = fork do
    $stderr.reopen(File::NULL)
    eval(text.gsub("VALUE", value), TOPLEVEL_BINDING, "a.rb")
    writer << Marshal.dump(TOPLEVEL_BINDING.eval("go").then { _1.is_a?(Proc) || _1.class.name == "Row" ? 1 : _1 }.inspect)
    writer.close
    exit!(0)
  end
  writer.close
  Process.wait(pid)
  text = reader.read
  text.empty? ? "raised" : Marshal.load(text)
end

if $PROGRAM_NAME == __FILE__
  rows = FORMS.select { |name, _| ARGV.empty? || ARGV.include?(name) }.map do |name, form|
    text = "#{ROW}#{form}\n"
    read = answer(text, "7") != answer(text, "nil")
    asked = methods_of(text)
    void = Sigfactory::VoidResults.new({ "a.rb" => text }, {}, [], ->(_, _) { false }).dropped(asked, ->(_, _) { true }).map(&:name)
    verdict = void.include?("shown") ? (read ? "MISS" : "void") : (read ? "read" : "left")
    puts format("%-6s %s%s", verdict, name, answer(text, "7") == "raised" ? " (raised)" : "")
    verdict
  end
  puts rows.tally.map { |k, v| "#{k} #{v}" }.join(", ")
end
