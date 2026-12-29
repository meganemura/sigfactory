# frozen_string_literal: true

require_relative "review_occurrences"
require_relative "missing_sends"

module Chain
  class ReviewProducers < MissingSends
    def details(request,modules)
      status = reason(request,modules)
      call = @roots.fetch(request)
      return [status,nil] unless Prism::CallNode === call
      dest = origin(call,@contexts.fetch(request))
      kind = if dest && dest.last != "initialize"
               FieldLookup.first(modules,dest).first
             elsif dest
               :constructor
             else
               :unknown
             end
      [status,kind]
    end

    def self.report(pairs,projects,tables)
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ReviewOccurrences.report(data,runs,projects) do |i,id,req|
        next unless req[2] == :call_node
        groups[scans[i].details(req,tables[i])] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
