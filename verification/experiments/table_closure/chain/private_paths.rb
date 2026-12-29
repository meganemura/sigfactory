# frozen_string_literal: true

require_relative "private_inputs"

module Chain
  class PrivatePaths
    def self.origin(root,extra,base,known)
      return :unmapped unless root
      return :base if base.include?(root)
      prefix = extra.include?(root) ? :contract : :slot
      [prefix,known.include?(root) ? :paid : :open]
    end

    def self.report(data,runs,projects)
      groups = Hash.new { |h,k| h[k] = Hash.new { |rows,id| rows[id] = Set.new } }
      gains = Hash.new { |h,k| h[k] = Set.new }
      PrivateInputs.report(data,projects) do |inputs,chosen,slack|
        paths = inputs.fetch([:reason,:path_check])
        data.each_with_index do |(graph,ids,extra,_,missing),i|
          model = Minimum.new(graph)
          paid = chosen.filter_map { |j,key| key if j == i }.to_set
          base = model.close([])
          known = model.close(paid)
          grants = {first: Set.new,all: Set.new}
          paths.each do |target,checks|
            next unless target.first == i
            checks.each do |app,_,fee|
              key,index,step = JSON.parse(fee.delete_prefix("review:"))
              request = runs.fetch(app)[5].fetch(key).fetch(index)
              raise unless PathPrice.keys(key,index,request,false).fetch(step) == fee
              source = origin(request.first,extra,base,known)
              stage = step.zero? ? :first : :later
              [stage,[stage,source],[:step,step]].each { |k| groups[k][target] << fee }
              grants[:all] << fee
              grants[:first] << fee if step.zero?
            end
          end
          grants.each do |kind,fees|
            gain = (model.close(paid | fees) - known) & (ids.to_set - missing)
            gain.each { |id| gains[kind] << [i,id] }
          end
        end
        yield gains[:all] - gains[:first],paths if block_given?
        masks = CohortCurve.masks(paths.keys.to_set,projects)
        groups.each { |k,v| p [k,CohortCurve.counts(v.keys.to_set,masks),PrivateInputs.floor(v,slack)] }
        %i[first all].each do |k|
          raise unless gains[k].subset?(paths.keys.to_set)
          p [:gain,k,CohortCurve.counts(gains[k],masks)]
        end
      end
    end
  end
end
