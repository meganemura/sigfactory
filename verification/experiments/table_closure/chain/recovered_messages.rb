# frozen_string_literal: true

require_relative "product_chains"

module Chain
  # A projected receiver is evidence only. Restore every original
  # occurrence together, then transfer only verified normal results.
  class RecoveredMessages < ProductChains
    attr_reader :audit

    def terminal(type,call)
      owner,side,info = stable_entry(type,call)
      return super unless info==0
      return if %i[raise fail throw exit abort exit! new].include?(call.name)
      token = "external:"+JSON.generate([["::#{owner}",side,call.name.to_s],nil])
      return unless @external.include?(token)
      @needs.merge(%i[native_provider external_coverage])
      token
    end

    def path(site,id,index)
      request,key,offset,positions = site
      body = defs.fetch(key,[]).first
      return unless body && !positions.empty? && positions.size==request.last.size
      nodes = ResponseRoute.nodes(body).to_set
      root = @roots[[offset,request[2]]]
      return unless nodes.include?(root)
      positions.each_with_index do |position,i|
        call = @calls[position]
        return unless nodes.include?(call) && call.name.to_s==request.last[i]
        return unless call.receiver.equal?(root)
        return if call.block || call.attribute_write? || call.safe_navigation?
        root = call
      end
      super
    end

    def recover(model,original,sites)
      @available = model.slots-model.missing
      @external = model.prices.select { |_,k| k==:external }.keys.to_set
      @receiver_bounds,@proofs_used,@barriers,@audit = {},{},{},{}
      @reviews = model.prices.select { |_,k| k==:review }.keys.to_set
      @known = model.replay(@reviews,all:true)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.each do |id|
        next unless model.graph.rows.fetch(id,[]).first&.stop==:call_result &&
          !model.missing.include?(id) && model.requirements[id].empty?
        edges = original.fetch(id,[])
        audit[id] = :alignment
        next unless edges.any? { |e| e.requires.include?(:free_result) }
        restored = rewrite(id,edges,sites[id])
        unless restored
          audit[id] = @barriers.fetch(id,:alignment)
          next
        end
        audit[id] = :residual
        next if restored.any? { |e| e.stop || e.message || e.requires.include?(:free_result) ||
          (e.literal && !Graph.exact?(e.literal)) }
        next if edges.any? { |e| e.kind!=:gate && !e.requires.include?(:free_result) && e.requires.include?(:dispatch) }
        restored += model.graph.rows[id].select { |e| e.kind==:gate }
        fees = restored.select { |e| e.kind==:gate }.map(&:source)
        next unless fees.all? { |fee| prices.fetch(fee,:review)==:review }
        fees.each do |fee|
          prices[fee] = :review
          graph.add(fee,:review,stop: :outside) unless graph.rows.key?(fee)
        end
        graph.rows[id] = restored.map do |e|
          e.kind==:gate ? e : e.with(requires:e.requires | [:recovered_message])
        end
        audit[id] = :linked
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
