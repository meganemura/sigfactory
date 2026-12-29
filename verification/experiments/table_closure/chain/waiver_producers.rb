# frozen_string_literal: true

require_relative "waiver_boundary"
require_relative "joint_tails"

module Chain
  class WaiverProducers
    def self.inspect_root(root,modules,dir,gems)
      name,singleton,method = JSON.parse(root.delete_prefix("external:")).first
      info = modules.dig(name.delete_prefix("::"),singleton ? "own" : "methods",method)
      return [:unknown,:unknown] unless Array === info && info.last == method &&
        info.first.match?(%r{\A/runbox/(app|gems)/})
      [OriginLimits.kind(root,modules),JointTails.lookup(info,dir,gems)]
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      cache = {}
      groups = Hash.new { |h,k| h[k] = Set.new }
      WaiverBoundary.report(data,runs,projects) do |i,id,checks,paid,states|
        next unless states.to_set == Set[:later,[:contract,:paid]]
        roots = checks.map do |fee|
          key,index, = JSON.parse(fee.delete_prefix("review:"))
          runs[i][5].fetch(key).fetch(index).first
        end.uniq
        results = roots.map do |root|
          next [:other,:other] unless paid.include?(root) && data[i][2].include?(root)
          cache[[i,root]] ||= inspect_root(root,tables[i],dirs[i],gems[i])
        end
        %i[origin tail].each_with_index do |label,j|
          groups[[label,results.map { _1[j] }.uniq.sort]] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p cache.values.tally
    end
  end
end
