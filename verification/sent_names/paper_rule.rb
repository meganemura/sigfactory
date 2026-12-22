# frozen_string_literal: true

# Texts for a rule that is not built: a computed send whose name is a required
# parameter of its def, never written there, where the texts bind nothing and
# every call of the def passes a literal symbol (Redefined.macro_calls holds
# the def), sends only those names. Each text runs in Ruby, which says whether
# it sends :evil, a name that no such call shows. MISS is a text where the rule
# as written settles the send and :evil is sent.
#
#   bundle exec ruby <this file>     in a checkout of sigfactory

$LOAD_PATH.unshift(File.join(Dir.pwd, "lib"))
require "prism"
require "open3"
require "sigfactory/workspace"
R = Sigfactory::Redefined

# The names each computed send is settled to, by the rule as written; nil where it is not.
def settled(texts)
  trees = texts.map { |path, text| [path, Prism.parse(text).value] }
  return "binds" if trees.any? { |_, tree| R.binds?(tree) }
  own = Set.new
  names = nil
  loop do
    # A settled send leaves the count: stand it as a literal send for the table.
    swapped = trees.map do |path, tree|
      text = +texts.fetch(path)
      own.select { _1[0] == path }.sort_by { -_1[1] }.each { |_, from, to, first| text[from...to] = ":#{first}".ljust(to - from) if text[from...to].size > first.size }
      [path, Prism.parse(text).value]
    end
    macros = R.macro_calls(swapped)
    found = []
    trees.each { |path, tree| walk(tree, nil, 0) { |node, definition, level| found << [path, node, definition, level] } }
    now = found.filter_map do |path, node, definition, level|
      first = node.arguments.arguments.first
      values = R.sent_values(first, definition, level, macros) or next
      [path, first.location.start_character_offset, first.location.end_character_offset, "zz", values]
    end
    names = now.map(&:last)
    keyed = now.to_set { _1.first(4) }
    break names.empty? ? nil : names if keyed == own
    own = keyed
  end
end

def walk(node, definition, level, &block)
  case node
  when Prism::DefNode then definition, level = node, 0
  when Prism::BlockNode, Prism::LambdaNode then level += 1
  when Prism::CallNode
    first = node.arguments&.arguments&.first
    yield node, definition, level if R::SENDS.include?(node.name) && first && !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)
  end
  node.compact_child_nodes.each { walk(_1, definition, level, &block) }
end

HEAD = "class Pic\n  def self.crop(*) = nil\nend\n"
# Each text ends by sending :evil under a name the calls of the def do not show.
T = {
  "plain" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)", false],
  "computed call of the def" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\nrun(gets_name, 1)", true],
  "name forwards a second name: send" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:public_send, gets_name)", true],
  "name forwards: method" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:method, gets_name).call", true],
  "name forwards: a definer" => ["def run(op, x) = Pic.send(op, x) { 7 }\nrun(:define_singleton_method, gets_name)\nPic.evil", true],
  "name forwards: an eval" => ["def run(op, x) = Pic.send(op, x)\nrun(:instance_eval, gets_name.to_s)", true],
  "two defs feed each other" => ["def one(op, x) = Pic.public_send(op, x)\ndef two(op, x) = Object.new.send(op, x)\none(:crop, 1)\ntwo(:then, 1) rescue nil", false],
  "a send through a def that a send reaches" => ["def one(op, x) = Pic.public_send(op, x)\ndef two(op, a, x) = Object.new.send(op, a, x)\none(:crop, 1)\ntwo(\"o\".then { :one }, gets_name, 1)", true],
  "a packed computed send" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\nsend(*[ \"ru\" + \"n\", gets_name, 1])", true],
  "an index def, ||=" => ["class Box\n  def [](op) = Pic.public_send(op)\n  def []=(op, v)\n  end\nend\nBox.new[:crop]\nBox.new[gets_name] ||= 1", true],
  "an index def, +=" => ["class Box\n  def [](op) = Pic.public_send(op).to_i\n  def []=(op, v)\n  end\nend\nBox.new[:crop]\nBox.new[gets_name] += 1", true],
  "an index def, dig" => ["class Box\n  def [](op) = Pic.public_send(op)\n  def dig(*k) = self[k.first]\nend\nBox.new[:crop]\n{ a: Box.new }.dig(:a, gets_name)", true],
  "a writer def, multiple assignment" => ["class Box\n  def op=(op)\n    Pic.public_send(op)\n  end\nend\nBox.new.op = :crop\nBox.new.op, _x = gets_name, 1", true],
  "a writer def, ||=" => ["class Box\n  def op = nil\n  def op=(op)\n    Pic.public_send(op)\n  end\nend\nBox.new.op = :crop\nBox.new.op ||= gets_name", true],
  "a writer def, for" => ["class Box\n  def op=(op)\n    Pic.public_send(op)\n  end\nend\nBox.new.op = :crop\nfor Box.new.op in [gets_name] do end", true],
  "a writer def, rescue" => ["class Box\n  def op=(op)\n    Pic.public_send(op.message)\n  end\nend\nBox.new.op = :crop rescue nil", false],
  "initialize, by new" => ["class Box\n  def initialize(op) = Pic.public_send(op)\nend\nclass Sub < Box\n  define_method(:go) { initialize(:crop) }\nend\nBox.new(gets_name)", true],
  "=== by case" => ["class Box\n  def ===(op) = Pic.public_send(op)\nend\nBox.new === :crop\ncase gets_name when Box.new then 1 end", true],
  "== by include?" => ["class Box\n  def ==(op) = Pic.public_send(op)\nend\nBox.new == :crop\n[Box.new].include?(gets_name)", true],
  "<=> by sort" => ["class Box\n  def <=>(op) = Pic.public_send(op).to_i\nend\nBox.new <=> :crop\n[Box.new, gets_name].max", true],
  "call, by a library" => ["class Box\n  def call(op) = Pic.public_send(op)\n  def to_proc = proc { |x| call(x) }\nend\nBox.new.call(:crop)", false],
  "call, by >>" => ["class Box\n  def call(op) = Pic.public_send(op)\nend\nBox.new.call(:crop)\n(proc { gets_name } >> Box.new).call", true],
  "each_entry: a library's callback" => ["class Box\n  def write(op) = Pic.public_send(op) && 0\nend\nBox.new.write(:crop)\n$stdout = Box.new\nbegin\n  $stdout << nil\nrescue\n  nil\nend\n$stdout = STDOUT", false],
  "$stdout, by print" => ["class Box\n  def write(op)\n    Pic.public_send(op)\n    0\n  end\nend\nBox.new.write(:crop)\n$stdout = Box.new\nprint gets_name\n$stdout = STDOUT", true],
  "method_missing" => ["class Box\n  def method_missing(op) = Pic.public_send(op)\n  def go = method_missing(:crop)\nend\nBox.new.go\nBox.new.evil", true],
  "method_added" => ["class Box\n  def self.method_added(op) = Pic.public_send(op)\n  method_added(:crop)\n  def evil = 1\nend", true],
  "inject by a computed name" => ["class Box\n  def run(op) = Pic.public_send(op)\nend\nBox.new.run(:crop)\n[Box.new, gets_name].inject((\"r\" + \"un\").to_sym)", true],
  "a name of a library's call, computed" => ["class Box\n  def run(op) = Pic.public_send(op)\nend\nBox.new.run(:crop)\n[Box.new, gets_name].reduce(%w[r un].join.to_sym)", true],
  "written by a pattern" => ["def run(op, x)\n  { a: x } => { a: op }\n  Pic.public_send(op)\nend\nrun(:crop, gets_name)", true],
  "written by a match" => ["def run(op, x)\n  /(?<op>\\w+)/ =~ x\n  Pic.public_send(op)\nend\nrun(:crop, gets_name.to_s)", true],
  "written by a rescue" => ["def run(op, x)\n  begin\n    raise KeyError\n  rescue => op\n    op = x\n  end\n  Pic.public_send(op)\nend\nrun(:crop, gets_name)", true],
  "written by for" => ["def run(op, x)\n  for op in [x] do end\n  Pic.public_send(op)\nend\nrun(:crop, gets_name)", true],
  "written in an eval" => ["def run(op, x)\n  eval(\"op = x\")\n  Pic.public_send(op)\nend\nrun(:crop, gets_name)", true],
  "written in an instance_eval" => ["def run(op, x)\n  instance_eval(\"op = x\")\n  Pic.public_send(op)\nend\nrun(:crop, gets_name)", true],
  "shadowed by a block" => ["def run(op, x)\n  [x].each { |op| Pic.public_send(op) }\nend\nrun(:crop, gets_name)", true],
  "a block's own _1" => ["def run(op, x) = [x].each { Pic.public_send(_1) }\nrun(:crop, gets_name)", true],
  "a proc's parameters" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\nproc { |f| f.run(gets_name, 1) }.call(self)", true],
  "ARGV of an eval" => ["def run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\neval([\"ru\", \"n(gets_name, 1)\"].join)", true],
  "a template's call" => ["require \"erb\"\ndef run(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\nERB.new([\"<%= ru\", \"n(gets_name, 1) %>\"].join).result", true],
  "try by a computed name" => ["class Object\n  def try(n, *a) = public_send(n, *a)\nend\ndef run(op, x) = Pic.public_send(op, x)\npublic def run2(op, x) = Pic.public_send(op, x)\nrun(:crop, 1)\nrun2(:crop, 1)\nObject.new.try(\"run\" + 2.to_s, gets_name, 1)", true],
  "a subclass's super" => ["class Box\n  def run(op) = Pic.public_send(op)\nend\nclass Sub < Box\n  define_method([\"ru\", \"n\"].join) { |_ = 1| super(gets_name) }\nend\nBox.new.run(:crop)\nSub.new.run", true],
  "super in a method of the same name, by a string" => ["class Box\n  def run(op) = Pic.public_send(op)\nend\nBox.new.run(:crop)\nClass.new(Box) { define_method(\"r\\u0075n\") { |_ = 1| super(gets_name) } }.new.run", true]
}
T.each do |name, (text, evil)|
  body = "#{HEAD}#{text}"
  names = settled({ "a.rb" => body })
  trace = "def gets_name = :evil\n$sent = []\nmodule Seen\n  def public_send(n, *a, &b) = ($sent << n.to_s; super)\n  def send(n, *a, &b) = ($sent << n.to_s; super)\n  def method(n) = ($sent << n.to_s; super)\nend\n"
  code = "#{trace}#{HEAD}Pic.singleton_class.prepend(Seen)\nPic.define_singleton_method(:method_missing) { |n, *a| n.to_s == 'evil' ? (STDERR.puts 'EVIL') : super(n, *a) }\n#{text}"
  _, err, = Open3.capture3(RbConfig.ruby, "-W0", "-e", code)
  seen = err.include?("EVIL") || (name == "name forwards: a definer" && !err.include?("EVIL") && err.empty?)
  mark = names.is_a?(Array) && seen ? "MISS" : names.is_a?(Array) ? "ok  " : "open"
  puts format("%-4s %-46s evil=%-5s settled=%s%s", mark, name, seen, names.inspect, seen == evil ? "" : "   (expected #{evil}; #{err[0, 110].inspect})")
end
