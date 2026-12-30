# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  class ParameterReviews < EntryPackets
    # Rebuild the entire formal, not an arbitrary subset of its call sites.
    # Keep a paid coverage review even for a single visible direct call.
    def apply(model,extra=[])
      @tokens = {}
      model.targets.grep(/^p:/).each do |id|
        rows = model.graph.rows.fetch(id,[])
        keys = rows.each_index.filter_map do |i|
          edge = rows[i]
          next unless %i[pass actual].include?(edge.kind) && edge.requires.include?(:dispatch) &&
            edge.requires.include?(:all_calls)
          token = "dispatch:"+JSON.generate([id,i])
          token if rows.any? { |e| e.kind==:gate && e.source==token }
        end
        @tokens[id] = keys unless keys.empty?
      end
      candidate = model.dup
      candidate.instance_variable_set(:@requirements,model.requirements.merge(@tokens.transform_values { [] }))
      super(candidate,extra)
    end

    def skip_entry?(id) = !@tokens.key?(id)

    def collect(id)
      result = super
      throw :blocked,:mixed if @routes[id].include?(:mixed)
      old = @model.graph.rows.fetch(id)
      added = (result-old).select { |e| e.kind==:gate }
      throw :blocked,:additional_review unless added.all? { |e| e==fee(@formal_index.fetch(id).first) }
      before = old.select { |e| %i[pass actual].include?(e.kind) }
      after = result.select { |e| e.kind==:actual }
      terms = ->(edges) { edges.map { |e| [e.source,e.literal] }.to_set }
      throw :blocked,:different unless terms.call(before)==terms.call(after)
      throw :blocked,:extra unless old.all? { |e| %i[pass actual gate].include?(e.kind) }
      needs = before.flat_map(&:requires) | [:parameter_review]
      result.reject { |e| e.kind==:gate && @tokens[id].include?(e.source) }.map do |edge|
        edge.kind==:actual ? edge.with(requires:edge.requires | needs) : edge
      end
    end
  end
end
