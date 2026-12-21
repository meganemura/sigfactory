# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

def local_name(node)
  node.name if node.is_a?(Prism::ConstantReadNode)
end

def single(clause)
  local_name(clause.exceptions.first) if clause.exceptions.size == 1
end

counts = Hash.new(0)
ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target" if files.empty?
  files.each do |file|
    tree = Prism.parse_file(file)
    abort "parse failed" unless tree.success?
    declarations = Hash.new { |h, k| h[k] = [] }
    tree.value.statements.body.grep(Prism::ClassNode).each do |node|
      declarations[local_name(node.constant_path)] << local_name(node.superclass)
    end
    tree.value.breadth_first_search do |node|
      if node.is_a?(Prism::RescueNode) && node.subsequent
        a = single(node)
        b = single(node.subsequent)
        if a && b && a != b && declarations[a] == [:StandardError] && declarations[a] == declarations[b]
          counts[:candidate] += 1
        elsif [node, node.subsequent].any? { |c| c.exceptions.any?(Prism::SplatNode) }
          counts[:spread] += 1
        else
          counts[:other] += 1
        end
      end
      false
    end
  end
end
p counts

class LeftError < StandardError; end
class RightError < StandardError; end
class ChildError < LeftError; end

def choose(error, a, b, x, y)
  raise error
rescue a
  x
rescue b
  y
rescue StandardError
  3
end

lines = ["import RescueSiblings", "open Sigfactory.RescueSiblings Sigfactory.RescueOrder"]
[LeftError, RightError, ChildError, IOError].each do |klass|
  path = klass.ancestors.filter_map { |c| { LeftError => 1, RightError => 2, StandardError => 3 }[c] }
  [[LeftError, RightError, 1, 2], [RightError, LeftError, 2, 1]].each do |a, b, x, y|
    result = choose(klass.new, a, b, x, y)
    terms = [x, y, 3].map { |id| "clause (fun _ => #{path}) #{id} #{id}" }
    lines << "#guard first 0 [#{terms.join(', ')}] == some #{result}"
  end
end
SelectorReplay.verify(lines)
