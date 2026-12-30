# frozen_string_literal: true

require_relative "product_union"

module Chain
  class ForwardedInputs < ProductUnion
    attr_reader :audit,:steps

    def apply(model,extra=[])
      @model = model
      @audit,@steps = {},Hash.new(0)
      prepare_actuals(extra)
      @sites = @calls.values + extra.map(&:node)
      @groups = {}
      @slices = {}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^p:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        edges = graph.rows.fetch(id,[])
        next unless STOPS.include?(edges.filter_map(&:stop).first)
        @limit = 0
        output = catch(:blocked) { transport(id,Set.new) }
        unless Array===output
          audit[id] = output
          next
        end
        out = output
        out.select { |e| e.kind==:gate }.each do |e|
          next if prices.key?(e.source)
          prices[e.source] = :review
          graph.add(e.source,:review,stop: :outside)
        end
        graph.rows[id] = out.uniq
        audit[id] = :linked
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end

    def fee(key)
      Edge.new(:gate,"dispatch:" + JSON.generate([method_id(key),"coverage"]),nil,nil,[],nil)
    end

    def exact_body?(key)
      defs.fetch(key,[]).one? && @modules.dig(key.first.delete_prefix("::"),"class")
    end

    def active?(call,key,fees)
      scope = @contexts[call]
      return false unless scope && exact_body?(key)
      if @in_block.include?(call)
        return false unless Prism::ConstantReadNode===call.receiver || Prism::ConstantPathNode===call.receiver
      end
      return true if constructor?(call,key,scope)
      recv = call.receiver
      if !recv || Prism::SelfNode===recv
        return false unless exact_body?(scope)
        owner = scope.first.delete_prefix("::")
        side = scope[1]
        hosts = @descendants[owner] | [owner]
      elsif Prism::ConstantReadNode===recv || Prism::ConstantPathNode===recv
        type = seed(recv,scope,receiver:true)
        return false unless type&.start_with?("singleton(::")
        hosts = [type.delete_prefix("singleton(::").delete_suffix(")")]
        side = true
      elsif Prism::LocalVariableReadNode===recv || Prism::InstanceVariableReadNode===recv
        if Prism::LocalVariableReadNode===recv
          flow = ExitSlice.analyze(defs.fetch(scope).first)
          leaves = flow&.values&.fetch(recv,nil)
          return false unless leaves&.one? && ExitSlice::Param===leaves.first
          source = parameter_id(scope,leaves.first.name)
        else
          return false if scope[1]
          source = field(scope,recv.name)
        end
        type = @model.seeds[source]
        return false unless Graph.exact?(type) && type.start_with?("::")
        klass = type.delete_prefix("::")
        return false unless @modules.dig(klass,"class")
        hosts = @descendants[klass] | [klass]
        side = false
      elsif Prism::CallNode===recv && recv.name==:new
        type = seed(recv,scope)
        return false unless Graph.exact?(type)
        hosts = [type.delete_prefix("::")]
        side = false
      else
        return false
      end
      defn = defs.fetch(key).first
      line = defn.location.start_line
      _,path,offset = @locations.find { |limit,*| limit>=line }
      return false unless path
      expected = [key.first.delete_prefix("::"),key[1],["/runbox/app#{path}",line-offset,key.last]]
      return false unless hosts.all? { |h| lookup(h,side,call.name.to_s)==expected }
      fees << Edge.new(:receiver_evidence,source,nil,nil,%i[receiver_ancestry field_identity],nil) if source
      true
    end

    def identity_packet?(call,scope)
      return false unless scope && !@in_block.include?(call) && defs.fetch(scope,[]).one?
      body = defs.fetch(scope).first
      return false unless Prism::StatementsNode===body.body && body.body.body==[call] && body.parameters
      params = body.parameters.compact_child_nodes
      args = call.arguments&.arguments || []
      return true if params.map(&:type)==[:forwarding_parameter_node] &&
        args.map(&:type)==[:forwarding_arguments_node]
      return false unless params.map(&:type)==[:rest_parameter_node,:keyword_rest_parameter_node]
      return false unless args.map(&:type)==[:splat_node,:keyword_hash_node]
      pairs = args.last.elements
      return false unless pairs.one? && Prism::AssocSplatNode===pairs.first
      [args.first.expression,pairs.first.value].zip(params).all? do |n,p|
        (n.nil? && p.name.nil?) || (Prism::LocalVariableReadNode===n && n.depth.zero? && n.name==p.name)
      end
    end

    # Keep the original caller's context for actual expressions. A method
    # coverage payment belongs to each wrapper as well as the destination.
    def packets(key,params,seen,fees)
      throw :blocked,:cycle if seen.include?(key) || seen.size>=10
      calls = possible_calls(key,params)
      throw :blocked,:absent if calls.empty?
      fees << fee(key)
      active = false
      packets = calls.flat_map do |kind,call|
        @limit+=1
        throw :blocked,:limit if @limit>500
        throw :blocked,:indirect unless %i[name constructor].include?(kind)
        throw :blocked,:dynamic if call.safe_navigation? || call.attribute_write?
        verified = active?(call,key,fees)
        scope = @contexts[call]
        if identity_packet?(call,scope)
          throw :blocked,:forwarder unless verified && call.name==key.last.to_sym
          active = true
          @steps[:packet]+=1
          packets(scope,defs.fetch(scope).first.parameters,seen | [key],fees)
        else
          active ||= verified
          [call]
        end
      end
      throw :blocked,:no_anchor unless active
      packets
    end

    def transport(id,seen)
      throw :blocked,:cycle if seen.include?(id) || seen.size>=10
      key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      out = @model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
      calls = packets(key,params,Set.new,out)
      calls.each do |call|
        mapping = nominal_bindings(params,call.copy(block:nil))
        throw :blocked,:binding unless Hash===mapping
        mode,expr = mapping[param.name]
        throw :blocked,:shape unless expr && %i[default actual].include?(mode)
        scope = mode==:default ? key : @contexts[call]
        if ProductCallers::TYPES.key?(expr.type)
          out << Edge.new(:actual,nil,ProductCallers::TYPES[expr.type],nil,[],nil)
          next
        end
        throw :blocked,:default if mode==:default
        throw :blocked,:scope unless scope
        leaves = enter(scope).values[expr]
        throw :blocked,:unknown unless leaves && !leaves.empty?
        leaves.each do |leaf|
          case leaf
          when ExitSlice::Param
            src = parameter_id(scope,leaf.name)
            if @model.targets.include?(src) && !@model.missing.include?(src) &&
                @model.requirements.fetch(src).empty? && !seen.include?(src)
              @steps[:named]+=1
              upstream = catch(:blocked) { transport(src,seen | [id]) }
              if Array===upstream
                @steps[:expanded]+=1
                out.concat(upstream)
                next
              end
            end
            throw :blocked,:unsupported unless @model.seeds.key?(src) ||
              (@model.targets.include?(src) && !@model.missing.include?(src))
            throw :blocked,:cycle if src==id || seen.include?(src)
            out << Edge.new(:actual,src,nil,nil,[],nil)
          when :nil
            out << Edge.new(:actual,nil,"nil",nil,[],nil)
          else
            throw :blocked,:producer unless leaf.respond_to?(:type) && ProductCallers::TYPES.key?(leaf.type)
            out << Edge.new(:actual,nil,ProductCallers::TYPES[leaf.type],nil,[],nil)
          end
        end
      end
      needs = %i[forwarded_input fixed_definitions input_superset all_calls reviewed_entry argument_binding body_identity]
      out.map { |e| e.kind==:actual ? e.with(requires:e.requires | needs) : e }
    end
  end
end
