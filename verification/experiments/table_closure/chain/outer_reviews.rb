# frozen_string_literal: true

require_relative "explicit_reviews"

module Chain
  class OuterReviews < ExplicitReviews
    def verify_outer(id,edges,gates)
      expected = gates.each_index.map { |i| "dispatch:"+JSON.generate([id,"outer",i]) }
      return :alignment unless gates.map(&:source).sort==expected.sort
      rows = @targets.fetch(id,[])
      return :body unless rows.size==1
      key,body,path = rows.first
      owner = key.first.delete_prefix("::")
      hosts = key[1] ? @modules.filter_map { |h,mod| h if mod.fetch("itself",[]).include?("<#{owner}>") } : @hosts.fetch(owner,[])
      return :caller if hosts.empty? || (key[1] && !hosts.include?(owner))
      expected_body = [owner,key[1],[path,body.location.start_line,key.last]]
      return :caller unless hosts.all? { |h| lookup(h,key[1],key.last)==expected_body }
      flow = OrderedSlice.analyze(body)
      return :control unless flow
      exits = flow.returns.to_a
      calls = exits.grep(Prism::CallNode)
      return :multiplicity unless calls.size==gates.size
      literals = (exits-calls).map { |n| n==:nil ? "nil" : LITERALS[n.type] if n==:nil || Prism::Node===n }
      returns = edges.reject { |e| e.kind==:gate || e.kind==:receiver_evidence }
      return :exit unless returns.all? { |e| e.kind==:return && !e.stop } &&
        literals.to_set==returns.filter_map(&:literal).to_set
      sources = returns.select(&:source)
      return :premise unless sources.all? { |e| e.requires.include?(:reviewed_dispatch) }
      used = Set.new
      calls.each do |call|
        return :dynamic if call.safe_navigation? || call.attribute_write? ||
          Requirements::REFLECTION.include?(call.name) || call.name==:method_missing
        if call.block
          return :escape unless Prism::BlockNode===call.block && ResponseRoute.nodes(call.block).none? do |n|
            %i[break_node return_node redo_node retry_node].include?(n.type)
          end
        end
        implicit = !call.receiver || Prism::SelfNode===call.receiver
        candidates = sources.select do |edge|
          status = if implicit
                     TailReviews.instance_method(:verify_call).bind_call(self,key,body,path,call,edge,eigen:key[1])
                   else
                     verify_call(key,body,path,call,edge,eigen:key[1])
                   end
          status==:verified
        end
        return :destination unless candidates.map(&:source).uniq.size==1
        used << candidates.first.source
      end
      used==sources.map(&:source).to_set ? :verified : :unmatched
    end

    def apply(model)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      graph.rows.each do |id,edges|
        next unless id.start_with?("m:")
        gates = edges.select { |e| e.kind==:gate && e.source.start_with?("dispatch:") &&
          JSON.parse(e.source.delete_prefix("dispatch:"))[1]=="outer" }
        next if gates.empty?
        @constructed = false
        status = verify_outer(id,edges,gates)
        gates.each { |g| audit[[id,g.source]] = status }
        next unless status==:verified
        needs = gates.flat_map(&:requires) | %i[outer_review fixed_definitions host_coverage]
        needs << :ordinary_new if @constructed
        graph.rows[id] = (edges-gates).map do |e|
          e.kind==:return ? e.with(requires:e.requires | needs) : e
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
