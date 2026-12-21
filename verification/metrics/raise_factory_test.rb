# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "prism"

def constant?(node)
  node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
end

def form(args)
  first, second = args
  strings = [Prism::StringNode, Prism::InterpolatedStringNode]
  return :class_message if args.size == 2 && constant?(first) && strings.include?(second.class)
  if args.size == 1 && first.is_a?(Prism::CallNode) && constant?(first.receiver) &&
     first.name == :new && !first.block && !first.safe_navigation?
    inner = first.arguments&.arguments
    return :new_message if inner&.size == 1 && strings.include?(inner.first.class)
  end
  :other
end

counts = Hash.new(0)
ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target" if files.empty?
  files.each do |file|
    tree = Prism.parse_file(file)
    abort "parse error" unless tree.success?
    tree.value.breadth_first_search do |node|
      if node.is_a?(Prism::CallNode) && !node.receiver && node.name == :raise && node.arguments
        counts[form(node.arguments.arguments)] += 1
      end
      false
    end
  end
end
p counts

class Plain < StandardError; end
class ViaNew < Plain
  def self.new(_) = super("edited")
end
class ViaInstance < Plain
  def exception = IOError.new("edited")
end
class ViaClass < Plain
  def self.exception(_) = super("edited")
end

def invoke(klass, explicit)
  explicit ? raise(klass.new("base")) : raise(klass, "base")
end

def caller_view(klass, explicit, reads)
  invoke(klass, explicit)
rescue Plain => e
  ".inr (0, #{reads ? "some #{code(e)}" : 'none'})"
end

def code(e) = { "base" => 0, "edited" => 1 }.fetch(e.message)

lines = ["import RaiseFactory", "open Sigfactory.RaiseFactory",
         "def handler (k : Nat) : Option Nat := if k == 0 then some 0 else none"]
changes = 0
[Plain, ViaNew, ViaInstance, ViaClass].product([true, false]).each do |klass, reads|
  rows = [true, false].map do |explicit|
    kind = klass == ViaInstance && explicit ? 1 : 0
    msg = (explicit ? [ViaNew, ViaInstance].include?(klass) : klass == ViaClass) ? 1 : 0
    result = begin
      caller_view(klass, explicit, reads)
    rescue IOError => e
      ".inl ⟨1, #{code(e)}⟩"
    end
    lines << "#guard observe handler (fun _ => #{reads}) ⟨#{kind}, #{msg}⟩ == #{result}"
    result
  end
  changes += 1 if rows.uniq.length == 2
end
SelectorReplay.verify(lines)
puts "#{changes}/8 changed caller views"
