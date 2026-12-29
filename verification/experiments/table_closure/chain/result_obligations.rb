# frozen_string_literal: true

require_relative "joint_input_floor"

module Chain
  module ResultObligations
    def self.trace(graph,id,paid)
      tags = Set.new
      gaps = Set.new
      queue = [id]
      seen = Set[id]
      queue.each do |key|
        if paid.include?(key)
          gaps << [:paid,key]
          next
        end
        graph.rows.fetch(key).each_with_index do |edge,j|
          next if edge.kind == :gate
          if edge.requires.include?(:free_result) || edge.message
            gaps << [:conversion,key,j]
          elsif edge.source
            queue << edge.source if seen.add?(edge.source)
          elsif edge.literal && Graph.exact?(edge.literal)
            tags << edge.literal
          else
            gaps << [:opaque,key,j]
          end
        end
      end
      [tags,gaps]
    end

    def self.report(data,projects)
      FamilyOverlap.report(data,projects) do |needs,_,score,chosen|
        groups = Hash.new { |h,k| h[k] = Set.new }
        conversions = Hash.new { |h,k| h[k] = Set.new }
        paid = chosen.group_by(&:first).transform_values { |rows| rows.map(&:last).to_set }
        needs.each_key do |target|
          i,id = target
          tags,gaps = trace(data[i].first,id,paid.fetch(i,Set.new))
          calls = gaps.select { |key| key.first == :conversion }
          calls.each { |key| conversions[[i,*key]] << target }
          status = tags.empty? ? :none : tags == Set["nil"] ? :nil_only : :other_tag
          groups[[calls.empty? ? :without : :with,status]] << target
          next if calls.empty?
          groups[calls.size == gaps.size ? :conversion_only : :additional_gaps] << target
          groups[calls.any? { |_,key,_| key == id } ? :direct : :forwarded] << target
        end
        yield conversions,needs.size-(3541-score) if block_given?
        masks = CohortCurve.masks(needs.keys.to_set,projects)
        groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
        ids,required,count,bound = JointInputFloor.floor(conversions,needs.size-(3541-score))
        p [CohortCurve.counts(ids,masks),required,count,bound,conversions.values.map(&:size).tally]
      end
    end
  end
end
