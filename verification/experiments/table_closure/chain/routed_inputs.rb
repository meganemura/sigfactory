# frozen_string_literal: true

require_relative "forwarded_inputs"

module Chain
  # Partition same-name calls by active implementation. A mixed host
  # set contributes the actual to every matching body. Never remove a
  # site unless the entire receiver set resolves elsewhere.
  class RoutedInputs < ForwardedInputs
    attr_reader :routes

    def skip_entry?(id) = id.include?("#initialize(")

    def apply(model,extra=[])
      @model = model
      prepare_actuals(extra)
      @sites = @calls.values + extra.map(&:node)
      @groups,@audit,@routes,@flows = {},{},{},{}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^p:/).each do |id|
        next if skip_entry?(id) || model.missing.include?(id) || !model.requirements.fetch(id).empty?
        @routes[id] = []
        result = catch(:blocked) { collect(id) }
        @audit[id] = Array===result ? :linked : result
        next unless Array===result
        result.select { |e| e.kind==:gate }.each do |e|
          next if prices.key?(e.source)
          graph.add(e.source,:review,stop: :outside)
          prices[e.source] = :review
        end
        graph.rows[id] = result.uniq
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end

    def leaves(scope,expr)
      flow = @flows[scope] ||= ExitSlice.analyze(defs.fetch(scope).first)
      values = flow&.values&.fetch(expr,nil)
      throw :blocked,:flow unless values && !values.empty?
      values
    end

    def receiver_set(call,scope,edges)
      recv = call.receiver
      owner = scope.first.delete_prefix("::")
      case recv
      when nil,Prism::SelfNode
        throw :blocked,:context if @in_block.include?(call)
        hosts = @descendants[owner].dup
        hosts << owner if scope[1]
        [hosts.uniq,scope[1]]
      when Prism::ConstantReadNode,Prism::ConstantPathNode
        type = seed(recv,scope,receiver:true)
        throw :blocked,:constant unless type&.start_with?("singleton(::")
        [[type.delete_prefix("singleton(::").delete_suffix(")")],true]
      when Prism::LocalVariableReadNode
        hosts = leaves(scope,recv).flat_map do |v|
          throw :blocked,:receiver unless ExitSlice::Param===v
          source = parameter_id(scope,v.name)
          type = @model.seeds[source]
          throw :blocked,:receiver unless type
          edges << Edge.new(:receiver_evidence,source,nil,nil,[:product],nil)
          ProductHoldout.normalize([type]).flat_map do |arm|
            throw :blocked,:receiver unless Graph.exact?(arm) && arm.start_with?("::")
            classes = @descendants[arm.delete_prefix("::")]
            throw :blocked,:receiver if classes.empty?
            classes
          end
        end
        [hosts.uniq,false]
      else throw :blocked,:receiver
      end
    rescue RBS::ParsingError
      throw :blocked,:receiver
    end

    def route(call,key,edges)
      scope = @contexts[call]
      throw :blocked,:unobserved unless scope
      hosts,side = receiver_set(call,scope,edges)
      throw :blocked,:no_host if hosts.empty?
      line = defs.fetch(key).first.location.start_line
      _,path,offset = @locations.find { |limit,*| limit>=line }
      throw :blocked,:position unless path
      expected = ["/runbox/app#{path}",line-offset,key.last]
      hits = hosts.map do |host|
        entry = lookup(host,side,key.last)
        throw :blocked,:unresolved unless entry
        next false unless entry.take(2)==[key.first.delete_prefix("::"),key[1]]
        throw :blocked,:position unless entry.last==expected
        true
      end
      hits.all? ? :here : hits.any? ? :mixed : :elsewhere
    end

    def producer(call,scope,edges)
      throw :blocked,:dynamic if call.block || call.attribute_write? || call.safe_navigation? ||
        Requirements::REFLECTION.include?(call.name) || call.name==:method_missing
      hosts,side = receiver_set(call,scope,edges)
      throw :blocked,:no_host if hosts.empty?
      sources = hosts.map do |host|
        owner,eigen,info = lookup(host,side,call.name.to_s)
        throw :blocked,:producer unless Array===info && info[2]==call.name.to_s
        target = ["::#{owner}",eigen,info[2]]
        bodies = defs.fetch(target,[])
        throw :blocked,:producer unless bodies.one?
        line = bodies.first.location.start_line
        _,file,start = @locations.find { |limit,*| limit>=line }
        throw :blocked,:position unless file && info==["/runbox/app#{file}",line-start,target.last]
        id = method_id(target)
        throw :blocked,:unknown unless @model.seeds.key?(id) ||
          (@model.targets.include?(id) && !@model.missing.include?(id))
        id
      end.uniq
      token = "dispatch:"+JSON.generate([method_id(scope),"input_source",call.location.start_offset])
      edges << Edge.new(:gate,token,nil,nil,[],nil)
      sources.map { |src| Edge.new(:actual,src,nil,nil,[:producer_identity],nil) }
    end

    def operand(id,call,params,param,edges)
      mapping = nominal_bindings(params,call.copy(block:nil))
      throw :blocked,:binding unless Hash===mapping
      mode,expr = mapping[param.name]
      throw :blocked,:shape unless expr
      scope = @contexts.fetch(call)
      values = if ProductCallers::TYPES.key?(expr.type)
                 [expr]
               elsif mode==:actual
                 leaves(scope,expr)
               else
                 throw :blocked,:default
               end
      values.flat_map do |leaf|
        next producer(leaf,scope,edges) if Prism::CallNode===leaf
        if ExitSlice::Param===leaf
          source = parameter_id(scope,leaf.name)
          throw :blocked,:cycle if source==id
          throw :blocked,:unknown unless @model.seeds.key?(source) ||
            (@model.targets.include?(source) && !@model.missing.include?(source))
          Edge.new(:actual,source,nil,nil,[],nil)
        else
          type = leaf==:nil ? "nil" : (ProductCallers::TYPES[leaf.type] if leaf.respond_to?(:type))
          throw :blocked,:producer unless type
          Edge.new(:actual,nil,type,nil,[],nil)
        end
      end
    end

    def collect(id)
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      edges = @model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
      possible_calls(key,params).each do |kind,call|
        state = catch(:blocked) do
          throw :blocked,:indirect unless kind==:name
          location = route(call,key,edges)
          edges.concat(operand(id,call,params,param,edges)) unless location==:elsewhere
          location
        end
        @routes[id] << state
      end
      reason = (@routes[id] - %i[here mixed elsewhere]).first
      throw :blocked,reason if reason
      throw :blocked,:no_anchor unless @routes[id].include?(:here)
      edges << fee(key)
      needs = %i[routed_inputs reviewed_entry all_calls fixed_definitions argument_binding input_superset]
      edges.map { |e| e.kind==:actual ? e.with(requires:e.requires | needs) : e }
    end
  end
end
