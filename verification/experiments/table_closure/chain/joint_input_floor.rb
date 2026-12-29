# frozen_string_literal: true

require_relative "family_overlap"

module Chain
  module JointInputFloor
    def self.floor(rows,slack)
      raise ArgumentError if slack.negative?
      weights = Hash.new(0)
      rows.each_value do |targets|
        targets.each { |target| weights[target] += Rational(1,targets.size) }
      end
      required = [weights.size-slack,0].max
      [weights.keys.to_set,required,rows.size,weights.values.sort.take(required).sum.ceil]
    end

    def self.partition(needs,uses)
      solo = needs.values.filter_map { |inputs| inputs.first if inputs.one? }.to_set
      groups = Hash.new { |h,k| h[k] = {} }
      uses.each do |input,targets|
        next if solo.include?(input)
        family = input[1]
        groups[:all][input] = groups[family][input] = targets
        next unless family == :reviews
        key = input.fetch(2)
        stage = if key.start_with?("review:memo:")
                  :memo
                elsif JSON.parse(key.delete_prefix("review:")).fetch(2).zero?
                  :initial
                else
                  :subsequent
                end
        groups[stage][input] = targets
        partners = targets.map { |id| needs.fetch(id).any? { |k| k[1] == :contracts } }.uniq
        label = partners.size == 1 ? (partners.first ? :with_contract : :without_contract) : :both
        groups[label][input] = targets
      end
      groups
    end

    def self.report(data,projects)
      FamilyOverlap.report(data,projects) do |needs,uses,score,_|
        slack = needs.size - (3541-score)
        bounds = partition(needs,uses).transform_values { |rows| floor(rows,slack) }
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        bounds.each do |label,(targets,required,total,minimum)|
          p [label,CohortCurve.counts(targets,masks),required,total,minimum]
        end
      end
    end
  end
end
