# frozen_string_literal: true

require_relative "guard_table"

module Chain
  module AnchorComponents
    def self.unanchored(row,known)
      graph,_,extra = row
      table = GuardTable.new(row)
      adjacent = Hash.new { |h,k| h[k] = Set.new }
      table.sources.each do |id,sources|
        deps = sources.dup
        graph.rows.fetch(id,[]).each do |edge|
          next if edge.kind == :gate || edge.message || edge.requires.include?(:free_result)
          deps << edge.source if extra.include?(edge.source)
        end
        deps.each do |key|
          adjacent[id] << key
          adjacent[key] << id
        end
      end
      seen = Set.new
      table.values.keys.filter_map do |id|
        next unless seen.add?(id)
        component = [id]
        component.each { |key| adjacent[key].each { |dep| component << dep if seen.add?(dep) } }
        next if component.any? { |key| known.include?(key) || !table.values.fetch(key,[]).empty? }
        component.select { |key| table.values.key?(key) }
      end
    end

    def self.widths(row,known) = unanchored(row,known).map(&:size)

    def self.report(data)
      sizes = []
      _,_,prices = PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }
          sizes.concat(widths(row,Minimum.new(row.first).close(paid)))
        end
      end
      p slots: sizes.sum, components: sizes.size, widths: sizes.tally,
        loose_floor: sizes.size - 393, fixed_floor: sizes.size - 393 + prices.fetch(:slot)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::AnchorComponents.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
