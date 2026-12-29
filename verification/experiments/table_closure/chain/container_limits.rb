# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class ContainerLimits < CapturedFormal
    def build
      @containers = {}.compare_by_identity
      super
    end

    def self.leaves(node)
      case node
      when Prism::HashNode, Prism::ArrayNode
        return [:empty] if node.elements.empty?
        node.elements.flat_map { leaves(_1) }
      when Prism::AssocNode
        leaves(node.key) + leaves(node.value)
      when Prism::ImplicitNode
        leaves(node.value)
      when Prism::SplatNode, Prism::AssocSplatNode
        [:splat]
      when Prism::CallNode
        [:send]
      when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode
        [:read]
      else
        Binding::LITERALS.key?(node.type) ? [:literal] : [:other]
      end
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::ArrayNode) || expr.is_a?(Prism::HashNode)
        graph.rows.fetch(target).drop(first).each do |edge|
          @containers[edge] ||= self.class.leaves(expr) if edge.stop == :container
        end
      end
      result
    end

    def classify(raw)
      raw.rows.filter_map do |id, edges|
        stops = edges.select(&:stop)
        next unless stops.map(&:stop).uniq == [:container]
        leaves = stops.flat_map { @containers.fetch(_1) }
        [id, %i[splat send other empty read literal].find { leaves.include?(_1) }]
      end.to_h
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, scan.classify(raw), linked, ids, extra, demands, missing]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::ContainerLimits.gather(*_1) }
  p runs.flat_map { _1[1].values }.tally
  data = Chain::PaidLimits.prepare(runs).zip(runs).map { |row,run| [*row.take(5),run[1]] }
  rows = Chain::PaidLimits.trials(data)
  simple = data.map { |row| [*row.take(5), row.last.select { |_,v| %i[read literal].include?(v) }.transform_values { :simple }] }
  rows[:simple] = Chain::PaidLimits.measure(simple,:simple)
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
