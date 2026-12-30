# frozen_string_literal: true

require_relative "entry_packets"

module Chain
  class OmissionPackets < EntryPackets
    def apply(model,extra=[])
      copy = super
      audit.each do |id,state|
        next unless state==:linked
        copy.graph.rows[id].each do |edge|
          token = edge.source
          next unless token&.start_with?("boundary:p:","boundary:v:")
          next if copy.prices[token]==:external
          raise "boundary collision" if copy.prices.key?(token) || copy.graph.rows.key?(token)
          copy.prices[token] = :external
          copy.graph.add(token,:outside,stop: :outside)
        end
      end
      copy
    end

    # A parameter lacking a usable product type can be priced explicitly.
    # Never use the unknown value as a receiver or a free seed.
    def transfer(id,source)
      return super unless source!=id && source.start_with?("p:","v:") &&
        %i[absent interface excluded].include?(@model.status[source]) &&
        !@model.prices.key?(source) && !@model.seeds.key?(source)
      @trace << :boundary
      @evidence << :boundary_input
      Edge.new(:actual,"boundary:"+source,nil,nil,[],nil)
    end

    def collect(id)
      super
    ensure
      if (param = @formal_index[id]&.last) && (packet = @packets[@formal_index[id].first])
        packet.sites.each do |state,_,mapping|
          next unless %i[here mixed].include?(state)
          mode = mapping[param.name]&.first
          @traces[id] << (mode || :missing_binding)
        end
      end
    end

    def skip_entry?(id)

      @model.graph.rows.fetch(id,[]).none? { |e| ProductUnion::STOPS.include?(e.stop) }
    end

    def prepare_actuals(extra)
      super
      @invocations = {}.compare_by_identity
      @contexts.each_key do |outer|
        next unless outer.name==:call && !outer.safe_navigation? && !outer.block
        inner = outer.receiver
        next unless Prism::CallNode===inner && !inner.receiver && !inner.block &&
          %i[method public_method].include?(inner.name) && inner.arguments&.arguments&.one?
        @invocations[inner] = outer
      end
    end

    # Only a captured Method immediately invoked in the same lexical frame.
    def possible_calls(key,params)
      super.map do |kind,call|
        outer = @invocations[call]
        next [kind,call] unless kind==:forward && outer && !@in_block.include?(call)
        scope = @contexts[call]
        next [kind,call] unless scope && !scope[1] && scope==@contexts[outer]
        hosts = @descendants[scope.first.delete_prefix("::")]
        next [kind,call] unless hosts.any? && hosts.all? { |h| lookup(h,false,call.name.to_s)==["Kernel",false,0] }
        next [kind,call] unless lookup("Method",false,"call")==["Method",false,0]
        direct = outer.copy(receiver:nil,name:key.last.to_sym)
        @contexts[direct] = scope
        @evidence << :immediate_method
        @trace << :immediate_method
        [:name,direct]
      end
    end

    def columns(params,call)
      result = super
      @trace << :omitted if result.values.any? { |mode,_| mode==:default }
      @trace << :supplied if result.values.any? { |mode,_| mode==:actual }
      return result unless call.arguments && !call.attribute_write? && !call.safe_navigation?
      args = call.arguments.arguments
      return result unless args.any? { |a| Prism::SplatNode===a } && !params.posts.empty?
      return result unless params.posts.all? { |p| Prism::RequiredParameterNode===p }
      return result if args.any? { |a| Prism::ForwardingArgumentsNode===a || Prism::KeywordHashNode===a }
      names = params.compact_child_nodes.filter_map { |n| n.name if n.respond_to?(:name) }
      return result unless names.uniq.size==names.size
      suffix = args.reverse.take_while { |n| !n.is_a?(Prism::SplatNode) }
      params.posts.reverse.zip(suffix).each do |p,operand|
        next unless operand
        @trace << :suffix
        result[p.name] = [:actual,operand]
      end
      result
    end

    def values_for(id,node,scope,edges,default=false)
      return super unless default && Prism::LocalVariableReadNode===node && node.depth.zero?
      _,params,param = @formal_index.fetch(id)
      prior = params.compact_child_nodes.take_while { |n| !n.equal?(param) }
      source = prior.select { |n| n.respond_to?(:name) && n.name==node.name }
      throw :blocked,:default_order unless source.one? && (params.requireds+params.optionals+params.keywords).include?(source.first)
      throw :blocked,:default_effect if ResponseRoute.nodes(params).any? do |n|
        n.type.to_s.match?(/local_variable_.*(write|target)/) ||
          (Prism::CallNode===n && Requirements::REFLECTION.include?(n.name))
      end
      @trace << :default_input
      @evidence << :default_input
      [transfer(id,parameter_id(scope,node.name))]
    end
  end
end
