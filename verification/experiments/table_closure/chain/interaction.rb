# frozen_string_literal: true

require_relative "combination"

module Chain
  class Interaction
    def initialize(tree, reference)
      scan = Source.new
      scan.scan(tree)
      @reference = reference
      @trials = [[], *Combination::RULES.map { [_1] }, Combination::RULES].map do |choice|
        graph = Combination.trial(scan.defs, choice)
        [graph, graph.close]
      end
    end

    def effects(graph, base, id, type)
      graph.close({id => type}, base: base).select { |k, a| k != id && a.decisions.include?(id) }
    end

    def measure
      available = @reference.filter_map do |id, (status, type, _)|
        next unless status == :typed && Graph.exact?(type)
        next unless @trials.all? { |graph, base| graph.rows.key?(id) && !base.key?(id) }
        [id, type]
      end
      pairs = available.map do |id, type|
        before, *singles, full = @trials.map { |graph, base| effects(graph, base, id, type) }
        independent = @trials.last.last
        lost = before.keys - full.keys - independent.keys
        gain = full.except(*before.keys)
        joint = gain.except(*singles.flat_map(&:keys))
        [before.size, full.size, gain, joint, lost.size, (before.keys & independent.keys).size]
      end
      additions = pairs.flat_map { _1[2].keys }
      { tried: pairs.size, before: pairs.map(&:first).tally, after: pairs.map { _1[1] }.tally,
        extra: additions.size, unique: additions.uniq.size, joint: pairs.sum { _1[3].size },
        lost: pairs.sum { _1[4] }, independent: pairs.sum { _1[5] },
        requires: pairs.flat_map { _1[3].values.map { |a| a.requires.to_a.sort } }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  p Chain::Interaction.new(Prism.parse(Input.read(ARGV.first)).value, inventory(ARGV.last)).measure
end
