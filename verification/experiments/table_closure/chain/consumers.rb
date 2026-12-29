# frozen_string_literal: true

require_relative "arrays"

module Chain
  class Consumers < Arrays
    GATES = %i[map pluck scan compact_blank literal].freeze
    attr_reader :observed

    def build
      @observed = []
      super
    end

    def replay(full)
      gates = GATES + [:join]
      assignments = (0..gates.size).flat_map { gates.combination(_1).to_a }
      baseline = full.reject { |_, a| a.requires.include?(:join_string) }
      assignments.map do |choice|
        trial = self.class.new.initialize_mode([:branch, :short_circuit] + choice)
        trial.defs.merge!(defs)
        trial.build
        actual = trial.close({})
        raise "Lost baseline" unless baseline.all? { |id, a| actual[id] == a }
        expected = full.select do |_, a|
          !a.requires.include?(:join_string) ||
            (choice.include?(:join) && (GATES - choice).none? { a.requires.include?(:"#{_1}_array") })
        end
        raise "Support mismatch" unless actual == expected
        [choice, actual.size - baseline.size]
      end.to_h
    end

    def gate(node)
      return :literal if node.is_a?(Prism::ArrayNode) && node.elements.none? { _1.is_a?(Prism::SplatNode) }
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation?
      args = node.arguments&.arguments || []
      case node.name
      when :map
        return unless args.empty?
        block = node.block
        return :map if block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode)
        return :map if block.is_a?(Prism::BlockNode) && ResponseRoute.nodes(block).none? { _1.is_a?(Prism::BreakNode) }
      when :pluck
        return :pluck if !node.block && !args.empty? && args.all? { _1.is_a?(Prism::SymbolNode) }
      when :scan
        return :scan if !node.block && args.one? && args.first.is_a?(Prism::RegularExpressionNode)
      when :compact_blank
        return :compact_blank if !node.block && args.empty?
      end
      nil
    end

    def edge(target, kind, key, expr, requires = [])
      if operation(expr) == :join
        name = gate(expr.receiver)
        observed << [target, name]
        if name && @enabled.include?(:join) && @enabled.include?(name)
          needs = requires + [:join_string, :"#{name}_array", :lexical_self]
          needs << :ordinary_block_exit if name == :map
          return graph.add(target, kind, literal: "::String", requires: needs)
        end
      end
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  reference = inventory(project)
  scan = Chain::Consumers.new.initialize_mode([:branch, :short_circuit, :join] + Chain::Consumers::GATES)
  scan.scan(tree)
  scan.build
  full = scan.close({})
  costs = scan.replay(full)
  p frontier: costs.group_by { |k, _| k.size }.transform_values { |rows| rows.map(&:last).max }
  gains = full.select { |_, a| a.requires.include?(:join_string) }
  support = gains.values.map do |answer|
    Chain::Consumers::GATES.select { answer.requires.include?(:"#{_1}_array") }
  end
  p sites: scan.observed.map(&:last).tally, gained: gains.size, support: support.tally,
    following: (gains.keys - scan.observed.map(&:first)).size,
    checks: gains.map { |id, a| reference.dig(id, 0) == :typed ? (a.type == reference[id][1] ? :agree : :different) : :unchecked }.tally
end
