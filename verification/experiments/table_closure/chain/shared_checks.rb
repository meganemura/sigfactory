# frozen_string_literal: true

require_relative "shared_reads"
require_relative "guard_table"

module Chain
  class SharedChecks
    def self.report(pairs,projects = pairs.map(&:last))
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      pairs.each_with_index do |pair,i|
        run,scan = CallShapes.collect_flow(*pair)
        row = MemoSources.connect(PaidLimits.prepare([run]),[run]).first
        table = GuardTable.new(row).solve
        checks = table.guards.to_set
        consumers = {}.compare_by_identity
        row[1].grep_v(/^m:.*#initialize$/).each do |id|
          next unless row.first.rows.fetch(id,[]).any? { |e| row[3].include?(e.source) }
          groups[:total] << [i,id]
          run[5].fetch(id,[]).each do |request|
            call = scan.call_sites(request)&.last
            next unless call
            (consumers[call] ||= Set.new) << id
          end
        end
        consumers.each_value do |ids|
          next if ids.size < 2
          counts[:shared_calls] += 1
          counts[:raw_redundant] += ids.size - 1
          ids.each { |id| groups[:shared] << [i,id] }
          (ids & checks).group_by { |id| table.values.fetch(id) }.each do |types,keys|
            next if keys.size < 2
            category = types == Set["nil"] ? :nil_only : :other
            counts[category] += keys.size - 1
            keys.each { |id| groups[category] << [i,id] }
          end
        end
      end
      masks = CohortCurve.masks(groups[:total],projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p counts
    end
  end
end

Chain::SharedChecks.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
