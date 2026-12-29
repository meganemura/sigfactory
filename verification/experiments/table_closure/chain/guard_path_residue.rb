# frozen_string_literal: true

require_relative "external_guard_calls"

module Chain
  module GuardPathResidue
    def self.audit(needs,paths)
      first = paths.keys.to_set
      later = Set.new
      contracts = Set.new
      paths.each do |(app,_,token),request|
        id,index,step = JSON.parse(token.delete_prefix("review:"))
        keys = PathPrice.keys(id,index,request,false)
        raise "wrong occurrence" unless step.zero? && keys.first == token
        keys.drop(1).each { |key| later << [app,:reviews,key] }
        contracts << [app,:contracts,request.first]
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      needs.each do |target,inputs|
        rest = inputs.to_set
        next unless rest.intersect?(first)
        groups[:affected] << target
        rest.subtract(first)
        groups[:first_only] << target if rest.empty?
        groups[:later] << target if rest.intersect?(later)
        groups[:reader] << target if rest.intersect?(contracts)
        groups[:whole_path] << target if rest.subset?(later)
        groups[:first_and_reader] << target if rest.subset?(contracts)
        rest.subtract(later).subtract(contracts)
        groups[:whole_path_and_reader] << target if rest.empty?
        rest.map { |k| k[1] }.uniq.each { |kind| groups[[:other,kind]] << target }
      end
      groups
    end

    def self.report(data,runs,scans,readers,projects)
      paths = {}
      population = nil
      selected = nil
      ExternalGuardCalls.report(data,runs,scans,readers,projects) do |needs,input,request,label,chosen|
        population = needs
        selected = chosen
        next unless %i[matched rest].include?(label)
        next unless JSON.parse(request.first.delete_prefix("external:")).first == ["::ActionController::StrongParameters",false,"params"]
        paths[input] = request
      end
      groups = audit(population,paths)
      yield groups[:whole_path_and_reader],population,paths,selected if block_given?
      masks = CohortCurve.masks(groups[:affected],projects)
      p paths.size,paths.values.map { |r| r.last.size }.tally
      %i[affected first_only later reader whole_path first_and_reader whole_path_and_reader].each { |k| groups[k] }
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
