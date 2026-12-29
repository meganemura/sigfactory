# frozen_string_literal: true

require_relative "private_inputs"
require_relative "result_guards"

module Chain
  class TerminalSupport
    def self.supported(table,allowed)
      selected,other = table.support.partition { |key,_| allowed.include?(key) }
      selected.map(&:last).reduce(Set.new,:|) - other.map(&:last).reduce(Set.new,:|)
    end

    def self.report(data,runs,projects,pairs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      PrivateInputs.report(data,projects) do |inputs,chosen|
        checks = inputs.fetch([:reason,:path_check])
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |j,key| key if i == j }.to_set
          known = Minimum.new(row.first).close(paid)
          table = GuardTable.new(row).solve
          eligible = ResultGuards.new.eligible(pairs[i].first,table)
          terminals = runs[i][5].select { |_,requests| requests.any? }.keys.to_set
          private_rows = Set.new
          later = Set.new
          checks.each do |target,fees|
            next unless target.first == i
            fees.each do |_,_,fee|
              key,_,step = JSON.parse(fee.delete_prefix("review:"))
              private_rows << key
              later << key if step.positive?
            end
          end
          {all: terminals,private: private_rows,later: later}.each do |label,rows|
            anchored = rows & table.guards.to_set
            nonnil = anchored.reject { |key| table.values.fetch(key) == Set["nil"] }.to_set
            {any: anchored,nonnil: nonnil,single_exit: nonnil & eligible}.each do |kind,allowed|
              ids = supported(table,allowed)
              yield i,table,allowed,ids-known if block_given? && label == :all && kind == :nonnil
              [allowed,ids,ids-known].each_with_index do |set,j|
                set.each { |key| groups[[label,kind,j]] << [i,key] }
              end
            end
            p [i,label,rows.size]
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,set| p [key,CohortCurve.counts(set,masks)] }
    end
  end
end
