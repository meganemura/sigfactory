# frozen_string_literal: true

require_relative "family_combinations"

module Chain
  class SendReviews
    def self.walk(graph,id,paid,values: false)
      seen = Set.new
      queue = [id]
      queue.each do |key|
        next unless key && !paid.include?(key) && seen.add?(key)
        graph.rows.fetch(key,[]).each do |edge|
          next if values && (edge.kind == :gate || edge.requires.include?(:free_result) || edge.message)
          queue << edge.source if edge.source
        end
      end
      seen
    end

    def self.trace(row,demands,id,paid,family: :send)
      graph,_,_,fees = row
      seen = walk(graph,id,paid)
      stops = seen.select do |key|
        graph.rows.fetch(key,[]).any? { |e| ResidualBoundaries.family(e.stop) == family }
      end.to_set
      reviews = seen & fees
      raise "missing joint requirement" if stops.empty? || reviews.empty?
      states = reviews.map do |fee|
        next :memo if fee.start_with?("review:memo:")
        target,index,step = JSON.parse(fee.delete_prefix("review:"))
        root = demands.fetch(target).fetch(index).first
        next :unmapped unless root
        next :later unless step.zero?
        next :direct if stops.include?(root)
        next :forward if walk(graph,root,paid,values: true).intersect?(stops)
        :separate
      end.uniq
      [states.one? ? states.first : :mixed,stops,reviews]
    end

    def self.report(data,runs,projects,family: :send)
      groups = Hash.new { |h,k| h[k] = Set.new }
      reasons = Hash.new(0)
      FamilyCombinations.report(data,projects) do |i,id,sets,paid|
        next unless sets == [[family,:reviews]]
        status,stops,reviews = trace(data[i],runs[i][5],id,paid,family: family)
        groups[status] << [i,id]
        kinds = stops.flat_map { |key| data[i].first.rows.fetch(key).filter_map(&:stop) }.uniq.sort
        reasons[[status,kinds]] += 1
        yield i,id,status,stops,reviews if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p reasons
    end
  end
end
