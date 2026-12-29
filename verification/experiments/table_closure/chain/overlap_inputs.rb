# frozen_string_literal: true

require_relative "assignment_overlap"

module Chain
  class OverlapInputs < AssignmentOverlap
    def self.classify(graph,sets)
      rows = Hash.new { |h,k| h[k] = Set.new }
      sets.each do |slots|
        slots.grep(/^p:/).each do |id|
          next unless graph.rows.fetch(id,[]).any?(&:stop)
          rows[id].merge(slots.grep(/^[mv]:/))
        end
      end
      rows.to_h do |id,others|
        kind = if others.any? { |other| graph.rows.fetch(other,[]).map(&:source).uniq == [id] }
                 :sole_input
               elsif others.any? { |other| graph.rows.fetch(other,[]).any? { _1.source == id } }
                 :one_input
               else
                 :no_edge
               end
        [id,kind]
      end
    end

    def self.groups(root,row)
      graph,ids = row
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      classify(graph,scan.overlaps(ids.to_set))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::OverlapInputs.groups(pair.first,data[i]) }
  Chain::PaidLimits.report(data, Chain::OverlapInputs.trials(data,groups), pairs.map(&:last))
end
