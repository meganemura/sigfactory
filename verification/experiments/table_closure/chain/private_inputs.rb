# frozen_string_literal: true

require_relative "family_overlap"

module Chain
  class PrivateInputs
    def self.floor(rows,slack)
      raise ArgumentError if slack.negative?
      sizes = rows.values.map(&:size).sort
      [sizes.size,[sizes.size-slack,0].max,sizes.sum,sizes.take([sizes.size-slack,0].max).sum]
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Hash.new { |rows,id| rows[id] = Set.new } }
      FamilyOverlap.report(data,projects) do |needs,uses,score,chosen|
        slack = needs.size - (3541 - score)
        uses.each do |input,targets|
          next unless targets.one?
          app,family,key,index = input
          reason = if index
                     data[app].first.rows.fetch(key).fetch(index).stop
                   elsif family == :reviews
                     key.start_with?("review:memo:") ? :memo_check : :path_check
                   else :contract end
          [:all,[:family,family],[:reason,reason]].each { |k| groups[k][targets.first] << input }
        end
        yield groups,chosen,slack if block_given?
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        groups.sort_by { |_,rows| -rows.size }.each do |k,rows|
          p [k,CohortCurve.counts(rows.keys.to_set,masks),floor(rows,slack)]
        end
      end
    end
  end
end
