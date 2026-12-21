# frozen_string_literal: true

require "psych"
require "prism"
require_relative "../lean/selector_replay"

module RestoreTree
  module_function

  def lower(node, depth)
    return ".unknown" if depth > 8 || node.tag || node.anchor

    case node
    when Psych::Nodes::Scalar
      return ".plain" if [Psych::Nodes::Scalar::SINGLE_QUOTED, Psych::Nodes::Scalar::DOUBLE_QUOTED].include?(node.style) && node.value != "<<"
    when Psych::Nodes::Mapping, Psych::Nodes::Sequence
      children = node.children
      return ".unknown" if children.size > 16
      if node.mapping?
        keys = children.each_slice(2).map(&:first)
        return ".unknown" unless keys.all?(&:scalar?) && keys.map(&:value).uniq.size == keys.size
      end
      return children.map { |child| lower(child, depth + 1) }.reduce(".plain") { |a, b| "(.pair #{a} #{b})" }
    end
    ".unknown"
  end

  def extract(bytes)
    return ".unknown" unless bytes.ascii_only? && bytes.bytesize <= 512
    docs = Psych.parse_stream(bytes).children
    return ".unknown" unless docs.one? && docs.first.root

    lower(docs.first.root, 0)
  rescue Psych::SyntaxError
    ".unknown"
  end

  class Inventory < Prism::Visitor
    attr_reader :counts

    def initialize
      super
      @counts = Hash.new(0)
    end

    def visit_call_node(node)
      receiver = node.receiver&.slice&.delete_prefix("::")
      if %w[Marshal YAML Psych Oj Ox].include?(receiver) && node.name.to_s.match?(/load|restore|parse/)
        @counts[[receiver, node.name, node.arguments&.arguments&.first&.type]] += 1
      end
      super
    end
  end

  def check(roots)
    cases = { %q({"x": ["a", 'b']}) => true, "[]" => true, "[2020-02-01]" => false,
              '[["x", !custom "b"]]' => false, '[&a "a", *a]' => false,
              '{"<<": {}}' => false, '{"x": [], "x": []}' => false,
              "" => false, "[" => false, "[]\n---\n[]" => false, "*a" => false }
    lines = ["import RestoreEntry", "open Sigfactory.RestoreEntry"]
    cases.each { |bytes, expected| lines << "#guard closed #{extract(bytes)} == #{expected}" }
    SelectorReplay.verify(lines)
    roots.each do |root|
      visitor = Inventory.new
      files = Dir.glob(File.join(root, "{app,lib}", "**", "*.rb"))
      raise "missing sources" if files.empty?
      files.each do |file|
        result = Prism.parse_file(file)
        raise "parse failed" unless result.success?
        visitor.visit(result.value)
      end
      p [File.basename(root), files.size, visitor.counts]
    end
  end
end

RestoreTree.check(ARGV) if $PROGRAM_NAME == __FILE__
