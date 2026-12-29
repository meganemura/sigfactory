# frozen_string_literal: true

require_relative "anchor_components"

module Chain
  module SingletonInputs
    def self.kind(row,id)
      graph,_,extra = row
      reasons = graph.rows.fetch(id,[]).filter_map do |edge|
        next if edge.kind == :gate
        next :send_result if edge.requires.include?(:free_result) || edge.message
        next :contract if extra.include?(edge.source)
        edge.stop || :other
      end.uniq
      reasons.one? ? reasons.first : :mixed
    end

    def self.each(data)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }
          known = Minimum.new(row.first).close(paid)
          AnchorComponents.unanchored(row,known).each do |component|
            next unless component.one?
            id = component.first
            yield i,id,kind(row,id)
          end
        end
      end
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      each(data) { |i,id,key| groups[key] << [i,id] }
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      p masks.map(&:size)
      groups.sort_by { |_,v| -v.size }.each { |key,set| p [key,CohortCurve.counts(set,masks),set.map { |_,id| id[0] }.tally] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::SingletonInputs.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
