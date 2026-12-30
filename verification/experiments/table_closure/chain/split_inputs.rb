# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  # Require an independently bounded, definitely routed call. A residual
  # decision covers just one remaining contribution, never the formal.
  class SplitInputs < EntryPackets
    PREFIX = "residual-actual:"

    def apply(model,extra=[])
      copy = super
      audit.each do |id,status|
        next unless status==:linked
        copy.graph.rows.fetch(id).each do |edge|
          next unless edge.kind==:actual && edge.source&.start_with?(PREFIX)
          copy.graph.add(edge.source,:outside,stop: :outside)
          copy.prices[edge.source] = :external
        end
      end
      copy
    end

    def collect(id)
      @traces[id] = []
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      throw :blocked,:ambiguous unless defs.fetch(key,[]).one?
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      packet = @packets[key] ||= build_packet(key,params)
      @trace = @traces[id] = packet.trace.dup
      @depth,@evidence = 0,packet.needs.dup
      @routes[id] = packet.sites.map(&:first)
      throw :blocked,:no_anchor unless @routes[id].include?(:here)
      edges = @model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate } + packet.edges
      anchor = false
      packet.sites.each_with_index do |(state,call,mapping),index|
        next if state==:elsewhere
        mode,expr = mapping[param.name]
        values = catch(:blocked) do
          throw :blocked,:unrouted unless %i[here mixed].include?(state)
          throw :blocked,:binding unless expr && %i[actual default].include?(mode)
          scope = mode==:default ? key : @contexts[call]
          values_for(id,expr,scope,edges,mode==:default)
        end
        if Array===values && !values.empty?
          anchor ||= state==:here
          edges.concat(values)
        else
          throw :blocked,:cycle if values==:cycle
          @trace << :residual
          @evidence << :split_input
          # Separate confirmation for this call and a distinct value
          # decision for each unresolved argument at this site.
          review = "dispatch:"+JSON.generate([method_id(key),"residual",index])
          edges << Edge.new(:gate,review,nil,nil,[],nil)
          token = PREFIX+JSON.generate([id,index])
          edges << Edge.new(:actual,token,nil,nil,[],nil)
        end
      end
      throw :blocked,:no_known_actual unless anchor
      throw :blocked,:unused unless @evidence.include?(:split_input)
      edges.map { |e| e.kind==:actual ? e.with(requires:e.requires | @evidence.to_a) : e }
    end
  end
end
