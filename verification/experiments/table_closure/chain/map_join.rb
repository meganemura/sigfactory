# frozen_string_literal: true

require_relative "arrays"

module Chain
  # The consumer needs an array result from map, not an element tag.
  class MapJoin < Arrays
    attr_reader :matches

    def build
      @matches = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      if operation(expr) == :join
        producer = expr.receiver
        if producer.is_a?(Prism::CallNode) && producer.name == :map && producer.block &&
           !producer.safe_navigation? && !producer.arguments
          block = producer.block
          reason = if block.is_a?(Prism::BlockArgumentNode)
                     block.expression.is_a?(Prism::SymbolNode) ? :symbol : :forwarded
                   elsif ResponseRoute.nodes(block).any? { _1.is_a?(Prism::BreakNode) }
                     :break
                   else
                     :literal
                   end
          @matches << [target, reason]
          if @enabled.include?(:shape) && [:literal, :symbol].include?(reason)
            return graph.add(target, kind, literal: "::String",
                             requires: requires + [:map_array, :ordinary_block_exit, :join_string, :lexical_self])
          end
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
  before, after = [[], [:shape]].map do |mode|
    scan = Chain::MapJoin.new.initialize_mode([:branch, :short_circuit] + mode)
    scan.scan(tree)
    scan.build
    scan
  end
  base = before.close({})
  expanded = after.close({})
  raise "Lost answer" unless base.all? { |k, v| expanded[k] == v }
  delta = expanded.except(*base.keys)
  p sites: after.matches.map(&:last).tally, gained: delta.size,
    downstream: (delta.keys - after.matches.map(&:first)).size,
    checks: delta.map { |id, a| reference.dig(id, 0) == :typed ? (a.type == reference[id][1] ? :agree : :different) : :unchecked }.tally
end
