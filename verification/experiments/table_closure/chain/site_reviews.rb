# frozen_string_literal: true

require_relative "parameter_reviews"

module Chain
  # Group by value origin rather than assuming that transformed graph
  # rows still have the source order of the calls.
  class SiteReviews < ParameterReviews
    attr_reader :removed

    def apply(model,extra=[])
      @removed = {}
      super
    end

    def producer(call,scope,edges)
      proof = []
      terms = super(call,scope,proof)
      # The parent checks every host against the unique definition
      # and source position. Only its own input_source fee is redundant.
      token = "dispatch:"+JSON.generate([method_id(scope),"input_source",call.location.start_offset])
      edges.concat(proof.reject { |e| e.kind==:gate && e.source==token })
      @evidence << :verified_producer
      terms
    end

    def collect(id)
      @traces[id] = []
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      throw :blocked,:ambiguous unless defs.fetch(key,[]).size==1
      packet = @packets[key] ||= build_packet(key,params)
      @trace = @traces[id] = packet.trace.dup
      @depth,@evidence = 0,packet.needs.dup
      states = @routes[id] = packet.sites.map(&:first)
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      throw :blocked,:no_anchor unless states.include?(:here)
      throw :blocked,:unresolved unless (states-%i[here elsewhere mixed]).empty?
      old = @model.graph.rows.fetch(id)
      throw :blocked,:extra unless old.all? { |e| %i[pass actual gate].include?(e.kind) }
      terms = Hash.new { |h,k| h[k]=[] }
      proof = packet.edges.dup
      packet.sites.each do |state,call,map|
        next if state==:elsewhere
        mode,expr = map[param.name]
        throw :blocked,:binding unless expr && %i[actual default].include?(mode)
        scope = mode==:default ? key : @contexts[call]
        values = values_for(id,expr,scope,proof,mode==:default)
        throw :blocked,:empty if values.empty?
        values.each { |e| terms[[e.source,e.literal]] << [state,e] }
      end
      throw :blocked,:additional_review if proof.any? { |e| e.kind==:gate && e!=fee(key) }
      before = old.reject { |e| e.kind==:gate }
      throw :blocked,:different unless before.map { |e| [e.source,e.literal] }.to_set==terms.keys.to_set
      verified = []
      updated = old.map.with_index do |edge,i|
        token = "dispatch:"+JSON.generate([id,i])
        next edge unless @tokens[id].include?(token)
        origins = terms.fetch([edge.source,edge.literal])
        next edge unless origins.all? { |state,_| state==:here }
        verified << token
        needs = origins.flat_map { |_,e| e.requires }
        edge.with(requires:edge.requires | needs | @evidence.to_a | [:site_review])
      end
      throw :blocked,:mixed if verified.empty?
      @removed[id] = verified
      updated.reject { |e| e.kind==:gate && verified.include?(e.source) } + proof
    end
  end
end
