# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class MissingAnchors < GuardTable
    def classify
      propagate
      unanchored = values.select { |_,v| v.empty? }.keys.to_set
      missing = sources.to_h { |id,deps| [id,deps & unanchored] }
      dropped = values.keys - solve(max_classes:Float::INFINITY).values.keys
      dropped.to_h do |id|
        kind = if unanchored.include?(id)
                 if sources[id].empty? then :root
                 elsif leaks[id] > 0 then :mixed_unknown
                 else :unanchored_user
                 end
               elsif missing[id].any? then :partial
               else :downstream
               end
        [id,kind]
      end
    end

    def self.report(data)
      groups = data.flat_map do |row|
        graph,_,extra = row
        new(row).classify.map do |id,kind|
          reasons = graph.rows.fetch(id,[]).reject { |e| e.kind == :gate }.map do |e|
            e.stop || (e.requires.include?(:free_result) ? :call_result : extra.include?(e.source) ? :contract : :other)
          end.uniq
          [kind,id[0],reasons.one? ? reasons.first : :mixed]
        end
      end
      p groups.map(&:first).tally
      p groups.select { |k,| k == :root }.map(&:last).tally.sort_by { |_,n| -n }
      p groups.map { |r| r.take(2) }.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::MissingAnchors.report(data)
end
