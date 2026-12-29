# frozen_string_literal: true

require_relative "contract_pairs"

module Chain
  class ContractReuse
    def self.partition(rows)
      rows.group_by { |app,_,_,root,name| [app,root,name] }.transform_values do |entries|
        entries.group_by { |_,_,fee| fee }.transform_values { |xs| xs.map { |i,id| [i,id] }.to_set }
      end
    end

    def self.report(data,runs,projects)
      rows = []
      ContractPairs.report(data,runs,projects) do |i,id,status,pairs|
        next unless status == :single_first
        fee,root,step = pairs.fetch(0)
        target,index, = JSON.parse(fee.delete_prefix("review:"))
        request = runs[i][5].fetch(target).fetch(index)
        raise unless request.first == root && step.zero?
        rows << [i,id,fee,root,request.last.fetch(step)]
      end
      groups = partition(rows)
      fees = groups.values.sum(&:size)
      raise unless fees == rows.map { |i,_,fee| [i,fee] }.uniq.size
      masks = CohortCurve.masks(rows.map { |i,id| [i,id] }.to_set,projects)
      p [groups.keys.map { _1.take(2) }.uniq.size,fees,groups.size,fees - groups.size]
      p groups.values.map(&:size).tally
      groups.values.group_by { |by_fee| by_fee.size > 1 }.each do |shared,entries|
        ids = entries.flat_map(&:values).reduce(Set.new,:|)
        p [shared,CohortCurve.counts(ids,masks),entries.map { _1.values.sum(&:size) }.max]
      end
    end
  end
end
