# frozen_string_literal: true

require_relative "guard_table"
require_relative "paid_limits"

module Chain
  module OpenGuardCauses
    def self.classify(row,open)
      raw = GuardTable.new(row).propagate
      narrow = GuardTable.new(row).solve.values
      wide = GuardTable.new(row).solve(max_classes: Float::INFINITY).values
      open.to_h do |id|
        tags = raw.values.fetch(id)
        reason = if narrow.key?(id)
                   tags == Set["nil"] ? :nil_only : :retained
                 elsif wide.key?(id)
                   :width
                 elsif !tags.empty?
                   :missing_branch
                 elsif raw.sources.fetch(id).empty?
                   :root
                 else
                   :unanchored
                 end
        [id,reason]
      end
    end

    def self.boundary(edges)
      inputs = edges.reject { |e| e.kind == :gate }
      return :no_edge if inputs.empty?
      labels = inputs.map do |e|
        if e.requires.include?(:free_result)
          :conversion
        elsif e.message
          :send
        elsif e.source
          :outside
        else
          :opaque
        end
      end.uniq
      labels.one? ? labels.first : :mixed
    end

    def self.report(data,projects)
      selected = nil
      base,followers,prices = PaidLimits.measure(data,nil) { |keys| selected = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |row,i|
        graph,ids,_,_,missing = row
        model = Minimum.new(graph)
        paid = selected.filter_map { |app,id| id if app == i }.to_set
        open = (model.inputs.keys.to_set & (ids - missing)) - model.close(paid)
        classify(row,open).each do |id,reason|
          groups[reason] << [i,id]
          groups[[:boundary,boundary(graph.rows.fetch(id,[]))]] << [i,id] if reason == :root
          groups[[:root,id[0]]] << [i,id] if reason == :root
        end
      end
      reference = base | followers
      masks = CohortCurve.masks(reference | groups.values.reduce(Set.new,:|),projects)
      p [prices,CohortCurve.counts(reference,masks)]
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
