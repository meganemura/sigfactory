# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "prism"

def bare?(node)
  node.is_a?(Prism::CallNode) && node.name == :raise && !node.receiver && !node.arguments && !node.block
end

def classify(body)
  return :tail_call if body.size == 2 && bare?(body.last) && body.first.is_a?(Prism::CallNode)
  return :tail_complex if bare?(body.last)
  guard = body.first
  return unless [Prism::IfNode, Prism::UnlessNode].include?(guard.class)
  return unless guard.predicate.is_a?(Prism::CallNode)
  branch = guard.statements&.body
  return unless branch&.size == 1 && bare?(branch.first)
  if guard.is_a?(Prism::IfNode)
    :if_nil if body.size == 1 && !guard.subsequent
  elsif body.size == 2 && !guard.else_clause && body.last.is_a?(Prism::FalseNode)
    :unless_false
  end
end

ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target" if files.empty?
  counts = Hash.new(0)
  files.each do |file|
    parsed = Prism.parse_file(file)
    abort "parse failure" unless parsed.success?
    parsed.value.breadth_first_search do |node|
      if node.is_a?(Prism::RescueNode) && node.statements
        kind = classify(node.statements.body)
        counts[kind] += 1 if kind
      end
      false
    end
  end
  p [File.basename(root), counts]
end

def predicate(x, log, write)
  log << 1 if write
  raise IOError if x == :error
  x
end

def guarded(error, unless_mode, x, log, write)
  raise error
rescue ArgumentError
  if unless_mode
    raise unless predicate(x, log, write)
    false
  else
    raise if predicate(x, log, write)
  end
end

lines = ["import RaiseGuard", "open Sigfactory.RaiseGuard Sigfactory.ControllerRenders"]
terms = { nil => ".inr .nil_", false => ".inr .false_", 0 => ".inr (.other 0)",
          "" => ".inr (.string 0)", error: ".inl 2" }
counts = Hash.new(0)
[false, true].product([false, true], terms.keys).each do |mode, write, x|
  log = []
  error = ArgumentError.new
  out = begin
    result = guarded(error, mode, x, log, write)
    { nil => ".inr .nil_", false => ".inr .false_" }.fetch(result)
  rescue ArgumentError => e
    raise unless error.equal?(e)
    ".inl 1"
  rescue IOError
    ".inl 2"
  end
  counts[out] += 1
  literal = mode ? ".false_" : ".nil_"
  lines << "#guard run 0 1 none #{mode} (#{write ? 1 : 0}, #{terms.fetch(x)}) #{literal} == (#{log.size}, #{out})"
end
SelectorReplay.verify(lines)
p counts
