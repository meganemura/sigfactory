# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

module ResultContext
  extend self

  def trace(child, parents)
    frames = []
    parents.reverse_each do |node|
      case node
      when Prism::StatementsNode
        frames << (node.body.last.equal?(child) ? :tail : :followed)
      when Prism::IfNode, Prism::UnlessNode
        return if node.predicate.equal?(child)
        frames << :branch
      when Prism::ElseNode
        frames << :branch
      when Prism::ArgumentsNode
        return unless node.arguments.one?
      when Prism::ReturnNode
        return unless node.arguments.equal?(child)
        frames << :explicit
      when Prism::DefNode, Prism::BlockNode
        return unless node.body.equal?(child)
        block = node.is_a?(Prism::BlockNode)
        return if block && frames.include?(:explicit)
        stop = frames.find { |f| %i[explicit followed].include?(f) }
        return [frames, stop == :followed ? :discarded : (block ? :block : :method)]
      else
        return
      end
      child = node
    end
    nil
  end

  def scan(source, lines)
    result = Prism.parse(source)
    raise "parse failure" unless result.success?
    sites = []
    stack = [[result.value, []]]
    until stack.empty?
      node, parents = stack.pop
      if node.is_a?(Prism::CallNode) && node.name == :insert_all
        frames, kind = trace(node, parents)
        sites << (kind || :unknown)
        if frames
          path = "[#{frames.map { |f| ".#{f}" }.join(",")}]"
          lines << "#guard carries #{path} == #{kind != :discarded}"
        end
      end
      node.compact_child_nodes.reverse_each { |c| stack << [c, parents + [node]] }
    end
    sites
  end
end

if __FILE__ == $PROGRAM_NAME
  lines = ["import ResultContext", "open Sigfactory.ResultContext"]
  totals = ARGV.map do |root|
    files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
    raise "empty manifest" if files.empty?
    files.flat_map { |file| ResultContext.scan(File.read(file), lines) }.tally
  end
  SelectorReplay.verify(lines)
  p totals
end
