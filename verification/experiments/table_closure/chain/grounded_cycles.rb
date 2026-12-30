# frozen_string_literal: true

require "tsort"
require_relative "family_stores"

module Chain
  class GroundedCycles < FamilyStores
    # A terminal store and the result of that assignment are one event.
    # The back edge cannot justify the value. Reopen the RHS instead.
    def terminal_source?(_key) = false

    def components(rows)
      children = ->(id,&block) { rows.fetch(id,[]).filter_map(&:source).each(&block) }
      TSort.strongly_connected_components(rows.method(:each_key),children).select do |ids|
        ids.size>1 || rows.fetch(ids.first,[]).any? { |e| e.source==ids.first }
      end
    end

    def rhs(id,ids)
      @current,@steps,@sources,@used = id,0,Set.new,Set.new
      @needs = Set[:family_stores,:all_stores,:reviewed_storage,:field_identity,:fixed_definitions,:host_coverage]
      events[id] = []
      values = collect(id)
      throw :stop,:circular_store if values.any? { |v| Slot===v && ids.include?(v.id) } || @sources.intersect?(ids.to_set)
      throw :stop,:storage_review unless @model.graph.rows.fetch(id).any? { |e| e.kind==:gate && e.source=="review:storage:#{id}" && @model.prices[e.source]==:review }
      graph = Graph.new
      values.each { |v| link(graph,id,v) }
      @sources.each { |src| graph.add(id,:receiver_evidence,source:src) }
      contracts[id] = @used.to_a
      graph.rows.fetch(id)
    end

    # Induct on the number of earlier calls (pass), or on the finite
    # normal return tree (return). Every internal edge must copy a value.
    # Keep all side conditions even when the recursive edge disappears.
    def reduce(ids,rows)
      throw :stop,:outside unless ids.all? { |id| @model.targets.include?(id) && !@model.missing.include?(id) }
      edges = ids.flat_map { |id| rows.fetch(id) }
      throw :stop,:unknown if edges.any? { |e| e.stop || e.message }
      fields = ids.grep(/^v:/)
      if fields.one? && ids.size==2 && ids.any? { |id| id.start_with?("m:") }
        id = fields.first
        return {id=>rows[id].select { |e| e.kind==:gate }+rhs(id,ids)}
      end
      kind = if ids.all? { |id| id.start_with?("m:") }
               :return
             elsif ids.all? { |id| id.start_with?("p:") }
               :pass
             end
      throw :stop,:alias unless kind
      internal,external = edges.partition { |e| ids.include?(e.source) }
      required = kind==:return ? :exit_coverage : :all_calls
      throw :stop,:not_transfer unless internal.all? { |e| e.kind==kind && e.requires.include?(required) }
      throw :stop,:ungrounded unless external.any? do |e|
        e.kind==kind && (e.literal || (e.source && @model.prices[e.source]!=:review))
      end
      needs = internal.flat_map(&:requires).uniq | [:grounded_cycle]
      summary = external.uniq.map { |e| e.with(requires:e.requires | needs) }
      ids.to_h { |id| [id,summary.dup] }
    end

    def apply(model)
      @model,@events = model,{}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      components(model.graph.rows).each do |ids|
        result = catch(:stop) { reduce(ids,model.graph.rows) }
        ids.each { |id| audit[id] = Hash===result ? :grounded : result }
        graph.rows.merge!(result) if Hash===result
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
