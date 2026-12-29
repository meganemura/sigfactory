# frozen_string_literal: true

require_relative "send_reviews"

module Chain
  class ReviewOccurrences
    def self.match(graph,linked,demands,stops,reviews)
      terminal = Set.new
      stops.each do |key|
        edges = linked.rows.fetch(key).select { |e| e.stop == :receiver }
        calls = demands.fetch(key,[])
        return :unmapped unless edges.size == calls.size
        projected = graph.rows.fetch(key).select { |e| e.stop == :receiver }
        retained = edges.zip(calls).reject { |_,req| req.first }
        return :unmapped unless projected.size == retained.size &&
          projected.zip(retained).all? { |edge,(original,_)| edge.equal?(original) }
        calls.each_with_index do |request,j|
          terminal << PathPrice.keys(key,j,request,false).last unless request.first
        end
      end
      return :partial unless terminal.subset?(reviews)
      return :chain unless terminal == reviews
      terminal.one? ? :single : :multiple
    end

    def self.report(data,runs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      tokens = Set.new
      forms = Hash.new { |h,k| h[k] = Set.new }
      SendReviews.report(data,runs,projects) do |i,id,status,stops,reviews|
        next unless status == :unmapped
        demands = runs[i][5]
        kind = match(data[i].first,runs[i][2],demands,stops,reviews)
        groups[kind] << [i,id]
        next unless kind == :single
        fee = reviews.first
        target,index,step = JSON.parse(fee.delete_prefix("review:"))
        tokens << [i,fee]
        req = demands.fetch(target).fetch(index)
        forms[[req[2],step]] << [i,id]
        yield i,id,req if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      [groups,forms].each { |g| g.each { |k,v| p [k,CohortCurve.counts(v,masks)] } }
      p tokens.size
    end
  end
end
