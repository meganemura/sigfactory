# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "prism"

def shapes(node, ancestors, counts)
  if node.is_a?(Prism::CallNode) && node.name == :raise && !node.receiver && !node.arguments && !node.block
    path = ancestors.reverse.take_while { |n| !n.is_a?(Prism::RescueNode) }
    key = if path.size == ancestors.size
            :outside
          elsif path.size == 1 && path.first.is_a?(Prism::StatementsNode) && path.first.body.last.equal?(node)
            :tail
          elsif path.size == 3 && [Prism::IfNode, Prism::UnlessNode].include?(path[1].class) &&
                path[1].statements&.body == [node]
            :guard
          else
            :other
          end
    counts[key] += 1
  end
  node.compact_child_nodes.each { |child| shapes(child, ancestors + [node], counts) }
end

ARGV.each do |root|
  counts = Hash.new(0)
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "no files" if files.empty?
  files.each do |file|
    result = Prism.parse_file(file)
    abort "parse error" unless result.success?
    shapes(result.value, [], counts)
  end
  p [File.basename(root), files.size, counts]
end

def within(outer)
  return yield unless outer
  raise IOError
rescue IOError
  yield
end

def handle(error, log, write, mode)
  raise error
rescue ArgumentError
  log << 1 if write
  raise TypeError if mode == :replace
  raise if mode == :again
  7
end

def cleanup(fail_body)
  raise ArgumentError if fail_body
  7
ensure
  raise
end

lines = ["import BareRaise", "open Sigfactory.BareRaise"]
[false, true].each do |outer|
  ctx = outer ? "(some 1)" : "none"
  [false, true].each do |flag|
    begin
      within(outer) { cleanup(flag) }
      abort "expected raise"
    rescue ArgumentError, IOError, RuntimeError => e
      code = { ArgumentError => 2, IOError => 1, RuntimeError => 0 }.fetch(e.class)
      pending = flag ? ".inl 2" : ".inr 7"
      lines << "#guard bare 0 #{ctx} (#{pending} : Sum Nat Nat) == #{code}"
    end
    { again: ".inr true", replace: ".inl 3", normal: ".inr false" }.each do |mode, term|
      log = []
      error = ArgumentError.new
      out = begin
        ".inr #{within(outer) { handle(error, log, flag, mode) }}"
      rescue ArgumentError, TypeError => e
        raise unless e.equal?(error) || e.is_a?(TypeError)
        ".inl #{e.equal?(error) ? 2 : 3}"
      end
      lines << "#guard handle 0 2 #{ctx} (#{flag ? 1 : 0}, #{term}) 7 == (#{log.size}, #{out})"
    end
  end
end
SelectorReplay.verify(lines)
puts "12 rescue and 4 ensure outcomes"
