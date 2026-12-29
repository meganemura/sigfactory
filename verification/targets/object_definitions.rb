# frozen_string_literal: true

require "json"
require "prism"

# Outline#define skips explicit receivers other than self. Count source
# occurrences separately: even two definitions of the same name in one
# test can belong to different objects. Never assign them to the test class.
module ObjectDefinitions
  def self.scan(text)
    parsed = Prism.parse(text)
    raise ArgumentError, "invalid Ruby" unless parsed.success?

    rows = []
    nodes = [parsed.value]
    until nodes.empty?
      node = nodes.pop
      nodes.concat(node.compact_child_nodes.reverse)
      next unless node.is_a?(Prism::DefNode) && node.receiver && !node.receiver.is_a?(Prism::SelfNode)

      parameters = node.parameters&.compact_child_nodes || []
      parameters.reject! { _1.is_a?(Prism::NoKeywordsParameterNode) }
      rows << { line: node.location.start_line, column: node.location.start_column,
                parameters: parameters.map(&:type), result: result(node.body) }
    end
    rows
  end

  # Describe syntax only. Do not infer a result from the last expression
  # of a sequence, which an early return might bypass.
  def self.result(body)
    return :empty unless body
    return :other unless body.is_a?(Prism::StatementsNode) && body.body.one?

    case body.body.first
    when Prism::IntegerNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode then :literal
    when Prism::CallNode then :call
    else :other
    end
  end

  def self.report(root)
    files = Dir.glob("{app,lib,test,spec}/**/*.rb", base: root)
    raise ArgumentError, "no Ruby files" if files.empty?

    rows = files.flat_map { scan(File.binread(File.join(root, _1))) }
    { files: files.size, definitions: rows.size, bodies: rows.map { _1[:result] }.tally,
      parameter_forms: rows.flat_map { _1[:parameters] }.tally }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby #{$PROGRAM_NAME} TARGET" unless ARGV.one?
  puts JSON.pretty_generate(ObjectDefinitions.report(ARGV.first))
end
