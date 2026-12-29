# frozen_string_literal: true

require_relative "../table_closure/chain/source"
require_relative "../table_closure/input"

module Dispatch
  module_function

  # One projected result per query. nil is an opaque body, "nil" a Ruby label.
  def classify(outputs, known_receiver: false)
    return [:empty] if outputs.empty?
    return [:alternative] if outputs.include?(nil)
    witness = outputs.first
    return [:alternative] if outputs.any? { _1 != witness }
    [known_receiver ? :forward : :extra, witness]
  end

  def measure(source, totals)
    scanner = Chain::Source.new.initialize_mode(%i[branch short_circuit receiver])
    scanner.scan(Prism.parse(source).value)
    graph = scanner.build
    closed = graph.close
    owners = scanner.defs.keys.reject { _1[1] }.group_by(&:last)
    graph.rows.each do |key, edges|
      next unless edges.any?(&:message)
      totals[:with_dispatch] += 1
      # A normal execution selects one input. Empty lists supply no
      # witness in the lexical model. Keep those paths in the audit.
      branches = edges.map do |edge|
        next [edge.literal || closed[edge.source]&.type] unless edge.message
        fixed = closed[edge.source]&.type
        choices = fixed ? [fixed] : owners.fetch(edge.message, []).map(&:first)
        choices.map { |owner| closed["m:#{owner}##{edge.message}"]&.type }
      end
      outputs = branches.flatten
      unresolved = edges.any? { |e| e.message && !closed.key?(e.source) }
      group = edges.one? ? :single : :multi
      result = classify(outputs, known_receiver: !unresolved)
      raise unless (result.first == :forward) == closed.key?(key)
      totals[[group, :lexical, result.first]] += 1
      totals[[group, :opaque]] += 1 if outputs.include?(nil)
      totals[[group, :missing]] += 1 if branches.any?(&:empty?)
      totals[[group, :complete, result.first]] += 1 if branches.none?(&:empty?)
      wide = unresolved ? outputs + [nil] : outputs
      open_result = classify(wide, known_receiver: !unresolved)
      totals[[group, :open, open_result.first]] += 1
      if edges.one?
        totals[[:owners, [outputs.size, 2].min, result.first]] += 1 if unresolved
        singleton = classify(outputs, known_receiver: outputs.one?)
        totals[[:singleton, singleton.first]] += 1
      end
      next unless result.first == :extra
      raise unless open_result == [:alternative]
      totals[[:extra, group, branches.any?(&:empty?)]] += 1
      totals[[:label, result.last]] += 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  totals = Hash.new(0)
  ARGV.each { |root| Dispatch.measure(Input.read(root), totals) }
  p totals
end
