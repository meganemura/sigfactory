# frozen_string_literal: true

require_relative "residual_origins"

module Chain
  class ResidualBoundaries
    def self.family(reason)
      case reason
      when :no_visible_call,:parameter_shape,:argument_shape,:unknown_value then :entry
      when :receiver,:external_call,:complex_call,:call_result,:external_constructor then :send
      when :local_binding,:expression,:container,:memoization,:complex_store,:control_flow then :local
      else :other end
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        reasons = edges.map { |_,_,reason| family(reason) }.uniq.sort
        groups[reasons] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      %i[entry send local other].each do |kind|
        touched = groups.select { |key,_| key.include?(kind) }.values.reduce(Set.new,:|)
        p [kind,CohortCurve.counts(touched,masks),[touched.size - 210,0].max]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ResidualBoundaries.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
