# frozen_string_literal: true

require_relative "private_paths"
require_relative "joint_tails"

module Chain
  class PrivateReturns
    def self.predecessors(checks,demands)
      checks.filter_map do |_,_,fee|
        key,index,step = JSON.parse(fee.delete_prefix("review:"))
        next if step.zero?
        demands.fetch(key).fetch(index).last.fetch(step-1)
      end.uniq
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      PrivatePaths.report(data,runs,projects) do |targets,paths|
        targets.each do |i,id|
          names = predecessors(paths.fetch([i,id]),runs[i][5])
          raise if names.empty?
          states = names.map do |name|
            cache[[i,name]] ||= begin
              entries = []
              tables[i].each_value do |mod|
                %w[methods own].each do |side|
                  methods = mod.fetch(side)
                  entries << methods[name] if methods.key?(name)
                end
              end
              state = JointDefinitions.status(entries,name)
              state == :single ? JointTails.lookup(entries.first,dirs[i],gems[i]) : state
            end
          end.uniq
          groups[states.sort] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p cache.values.tally
    end
  end
end
