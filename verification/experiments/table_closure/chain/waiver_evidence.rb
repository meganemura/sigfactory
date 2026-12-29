# frozen_string_literal: true

require_relative "waiver_boundary"
require_relative "base_premises"

module Chain
  class WaiverEvidence
    def self.status(root,step,syntax,free,trace)
      return :intermediate if step.positive?
      return :literal if syntax[root]&.any?
      return :unavailable unless free.include?(root)
      tags,types = trace.trace(root)
      return :opaque if types.empty? || !tags.subset?(Set[:premise])
      tags.empty? ? :unconditional : :conditional
    end

    def self.report(data,runs,projects,pairs)
      evidence = data.each_with_index.map do |row,i|
        [BasePremises.new.syntax(pairs[i].first),Minimum.new(row.first).close([]),ScoreProvenance.new(row,Set.new)]
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      checks = {}
      WaiverBoundary.report(data,runs,projects) do |i,id,fees|
        states = fees.map do |fee|
          checks[[i,fee]] ||= begin
            next :memo if fee.start_with?("review:memo:")
            target,index,step = JSON.parse(fee.delete_prefix("review:"))
            root = runs[i][5].fetch(target).fetch(index).first
            status(root,step,*evidence[i])
          end
        end
        groups[states.uniq.sort] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p checks.values.tally
    end
  end
end
