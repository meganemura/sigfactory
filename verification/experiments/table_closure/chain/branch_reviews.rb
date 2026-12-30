# frozen_string_literal: true

require_relative "tail_reviews"
require_relative "ordered_slice"

module Chain
  class BranchReviews < TailReviews
    def certify_branch(id,edges,index)
      edge = edges[index]
      return :shape unless edge && edge.kind==:return && edge.source &&
        edge.requires.include?(:lexical_self) && edge.requires.include?(:dispatch)
      hits = @targets.fetch(id,[])
      return :body unless hits.one?
      key,d,path = hits.first
      return :singleton if key[1] && !@modules.dig(key.first.delete_prefix("::"),"itself")
      source = edge.source
      name = if source.start_with?("external:")
               JSON.parse(source.delete_prefix("external:")).first.last
             elsif source.start_with?("m:")
               source.split(/[.#]/).last
             end
      return :name unless String===name && !name.empty?
      flow = OrderedSlice.analyze(d)
      return :flow unless flow
      # Graph transformations can change edge order. Require matching
      # source multiplicity and the same dispatch on every occurrence of its name.
      calls = ResponseRoute.nodes(d).grep(Prism::CallNode).select { |c| c.name.to_s==name }
      return :absent if calls.empty?
      return :multiplicity unless edges.count { |e| e.kind==:return && e.source==source }==calls.size
      calls.each do |call|
        return :not_exit unless flow.returns.include?(call)
        return :receiver unless receiver_allowed?(call) &&
          !call.block && !call.attribute_write? && !call.safe_navigation? &&
          call.name!=:method_missing && !Requirements::REFLECTION.include?(call.name)
        state = verify_call(key,d,path,call,edge,eigen:key[1])
        return state unless state==:verified
      end
      :verified
    end

    def receiver_allowed?(call) = !call.receiver || Prism::SelfNode===call.receiver
    def review_evidence = %i[fixed_definitions host_coverage branch_review]

    def review_target?(id) = id.start_with?("m:")

    def apply(model)
      g = Graph.new
      g.rows.merge!(model.graph.rows)
      g.rows.each do |id,edges|
        next unless review_target?(id)
        updated = edges.dup
        edges.each do |gate|
          token = gate.source
          next unless gate.kind==:gate && token.to_s.start_with?("dispatch:")
          dest,index = JSON.parse(token.delete_prefix("dispatch:"))
          status = :token
          if dest==id && Integer===index && index>=0 && edges.count { |e| e.source==token }==1
            status = certify_branch(id,edges,index)
            if status==:verified
              proof = edges[index].requires | gate.requires | review_evidence
              updated[index] = edges[index].with(requires:proof)
              updated[edges.index(gate)] = nil
            end
          end
          audit[[id,token]] = status
        end
        g.rows[id] = updated.compact
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,g)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
