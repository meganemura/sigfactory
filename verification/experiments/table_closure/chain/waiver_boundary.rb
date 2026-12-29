# frozen_string_literal: true

require_relative "joint_sources"
require_relative "private_paths"

module Chain
  class WaiverBoundary
    def self.rows(row,paid)
      graph,ids,_,fees,missing = row
      model = Minimum.new(graph)
      known = model.close(paid)
      targets = ids.grep_v(/^m:.*#initialize$/).to_set - missing
      gain = (model.close(paid | fees) - known) & targets
      gain.to_h do |id|
        checks = JointSources.boundary(model,id,known)
        raise "bad requirements" unless !checks.empty? && checks.subset?(fees)
        [id,checks]
      end
    end

    def self.report(data,runs,projects)
      chosen = nil
      base,following, = PaidLimits.measure(data,nil,reserved: 4) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      tokens = Hash.new { |h,k| h[k] = Set.new }
      sizes = Hash.new(0)
      data.each_with_index do |row,i|
        paid = chosen.filter_map { |app,key| key if app == i }.to_set
        model = Minimum.new(row.first)
        known = model.close(paid)
        free = model.close([])
        rows(row,paid).each do |id,checks|
          states = checks.map do |fee|
            if fee.start_with?("review:memo:")
              state = :memo
            else
              key,index,step = JSON.parse(fee.delete_prefix("review:"))
              request = runs[i][5].fetch(key).fetch(index)
              state = step.zero? ? PrivatePaths.origin(request.first,row[2],free,known) : :later
            end
            tokens[state] << [i,fee]
            state
          end
          groups[states.uniq.sort_by(&:to_s)] << [i,id]
          sizes[checks.size] += 1
          yield i,id,checks,paid,states.uniq if block_given?
        end
      end
      gain = groups.values.reduce(Set.new,:|)
      masks = CohortCurve.masks(base | following | gain,projects)
      p [CohortCurve.counts(base | following,masks),CohortCurve.counts(gain,masks)]
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p tokens.transform_values(&:size),sizes
    end
  end
end
