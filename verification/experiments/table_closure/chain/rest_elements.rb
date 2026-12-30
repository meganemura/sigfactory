# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  # A rest slot describes one element. No result here can supply the
  # container seen by a method-body read.
  class RestElements < EntryPackets
    attr_reader :forms

    def from_product(id,edges)
      throw :blocked,:unknown_receiver unless @model.seeds.key?(id)
      super
    end

    # Mirror the paid boundary used by returns and fields. A scalar
    # transfer cannot use another rest slot as a container.
    def transfer(id,source)
      if (formal = @formal_index[source])
        _,params,param = formal
        throw :blocked,:rest_as_container if [params.rest,params.keyword_rest,params.block].include?(param)
      end
      if source.start_with?("p:","v:") && %i[interface absent excluded].include?(@model.status[source]) &&
          !@model.prices.key?(source) && !@model.seeds.key?(source)
        @evidence << :boundary_input
        @trace << :boundary_input
        return Edge.new(:actual,"boundary:"+source,nil,nil,[],nil)
      end
      super
    end


    def skip_entry?(id)
      @model.graph.rows.fetch(id,[]).filter_map(&:stop).first!=:parameter_shape
    end

    def apply(model,extra=[])
      @forms = {}
      @consumed = model.graph.rows.values.flatten.filter_map(&:source).to_set
      copy = super
      audit.each do |id,result|
        next unless result==:linked
        copy.graph.rows[id].each do |edge|
          token = edge.source
          next unless token&.start_with?("boundary:")
          raise "fee collision" if copy.prices.fetch(token,:external)!=:external
          copy.prices[token] = :external
          copy.graph.add(token,:outside,stop: :outside) unless copy.graph.rows.key?(token)
        end
      end
      copy
    end

    def elements(params,param,call)
      bare = expanded_call(call.copy(block:nil))
      mapping = nominal_bindings(params,bare)
      throw :blocked,:open_arguments unless Hash===mapping
      args = (bare.arguments&.arguments || []).dup
      kw = args.pop if Prism::KeywordHashNode===args.last
      if param==params.keyword_rest
        names = params.keywords.map(&:name)
        return [] unless kw
        return kw.elements.filter_map do |pair|
          throw :blocked,:open_keywords unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          pair.value unless names.include?(pair.key.unescaped.to_sym)
        end
      end
      throw :blocked,:positional_hash if kw && params.keywords.empty? && !params.keyword_rest
      args.pop(params.posts.size)
      args.drop(params.requireds.size+params.optionals.size)
    end

    def collect(id)
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      forms[id] = param.type
      return super unless param==params.rest || param==params.keyword_rest
      throw :blocked,:container_use if @consumed.include?(id)
      throw :blocked,:ambiguous unless defs.fetch(key,[]).one?
      packet = @packets[key] ||= build_packet(key,params)
      @trace = @traces[id] = packet.trace.dup
      @depth,@evidence = 0,packet.needs.dup
      @evidence << :rest_elements
      states = @routes[id] = packet.sites.map(&:first)
      reason = (states - %i[here elsewhere mixed]).first
      throw :blocked,reason if reason
      throw :blocked,:no_anchor unless states.include?(:here)
      edges = @model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate } + packet.edges
      values = []
      packet.sites.each do |state,call,_|
        next if state==:elsewhere
        elements(params,param,call).each do |node|
          throw :blocked,:context_value if state==:mixed && !ProductCallers::TYPES.key?(node.type)
          terms = values_for(id,node,@contexts[call],edges)
          throw :blocked,:empty if terms.empty?
          values.concat(terms)
        end
      end
      throw :blocked,:empty_rest if values.empty?
      edges + values.map { |e| e.with(requires:e.requires | @evidence.to_a) }
    end
  end
end
