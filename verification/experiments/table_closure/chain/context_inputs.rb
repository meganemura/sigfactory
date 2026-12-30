# frozen_string_literal: true

require_relative "receiver_inputs"

module Chain
  # A site can widen a known entry even when its self is unbounded.
  # Never use such a site to establish that the entry is active.
  class ContextInputs < ReceiverInputs
    # Blocks can be run with instance_exec. Restore lexical self only
    # for a complete nesting path of primitive, ordinary yields.
    def prepare_actuals(extra)
      super
      @paths = {}.compare_by_identity
      defs.each_value do |bodies|
        next unless bodies.one?
        walk = lambda do |node,path|
          @paths[node] = path if Prism::CallNode===node
          node.compact_child_nodes.each do |child|
            nested = Prism::BlockNode===child ? path+[node] : path
            walk.call(child,nested)
          end
        end
        walk.call(bodies.first,[])
      end
    end

    def receiver_set(call,scope,edges)
      return super unless @in_block.include?(call) && (!call.receiver || Prism::SelfNode===call.receiver)
      path = @paths[call]
      throw :blocked,:context unless path && !path.empty?
      proof = []
      path.each do |outer|
        throw :blocked,:context unless Prism::CallNode===outer
        state = catch(:blocked) { receiver_set(outer,scope,proof) }
        throw :blocked,:context unless Array===state
        hosts,side = state
        throw :blocked,:context if hosts.empty?
        allowed = case outer.name
                  when :each then %w[Array Hash Range]
                  when :times then %w[Integer]
                  when :tap,:then,:yield_self then %w[Kernel]
                  else []
                  end
        throw :blocked,:context unless hosts.all? do |host|
          owner,eigen,body = lookup(host,side,outer.name.to_s)
          allowed.include?(owner) && !eigen && body==0
        end
        token = [method_id(scope),"lexical_yield",outer.location.start_offset]
        proof << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
      end
      edges.concat(proof.uniq)
      @trace << :ordinary_yield
      @evidence << :ordinary_yield
      owner = scope.first.delete_prefix("::")
      hosts = @descendants[owner].dup
      hosts << owner if scope[1]
      [hosts.uniq,scope[1]]
    end

    def collect(id)
      @uncertain = Set.new
      @forwarded = {}
      super
    end

    def possible_calls(key,params)
      super.map do |kind,call|
        next [kind,call] unless kind==:forward
        scope = @contexts[call]
        next [kind,call] unless scope && %i[send public_send __send__].include?(call.name)
        next [kind,call] if call.receiver || @in_block.include?(call) || call.block
        owner = scope.first.delete_prefix("::")
        hosts = @descendants[owner].dup
        hosts << owner if scope[1]
        primitive = call.name==:__send__ ? "BasicObject" : "Kernel"
        next [kind,call] if hosts.empty? || !hosts.all? { |h| lookup(h,scope[1],call.name.to_s)==[primitive,false,0] }
        args = call.arguments.arguments.drop(1)
        direct = call.copy(name:key.last.to_sym,arguments:args.empty? ? nil : call.arguments.copy(arguments:args))
        @contexts[direct] = scope
        @forwarded[direct] = call
        [:name,direct]
      end
    end

    def route(call,key,edges)
      if (original = @forwarded[call])
        token = [method_id(@contexts.fetch(call)),"entry_forward",original.location.start_offset]
        edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
        @evidence << :native_forward
        @trace << :forward
      end
      state = catch(:blocked) { super }
      return state if %i[here elsewhere mixed].include?(state)
      throw :blocked,state unless %i[unobserved context].include?(state)
      @trace << state
      @uncertain << call
      @evidence << :context_superset
      :mixed
    end

    def operand(id,call,params,param,edges)
      return super unless @uncertain.include?(call)
      mapping = nominal_bindings(params,call.copy(block:nil))
      throw :blocked,:context_binding unless Hash===mapping
      mode,expr = mapping[param.name]
      throw :blocked,:context_shape unless expr
      if (type = ProductCallers::TYPES[expr.type])
        @trace << :literal
        return [Edge.new(:actual,nil,type,nil,[],nil)]
      end
      # Block self can change. Only lexical values independent of self
      # survive this boundary. Never resolve an implicit producer here.
      scope = @contexts[call]
      throw :blocked,:context_value unless scope && mode==:actual && Prism::LocalVariableReadNode===expr
      terms = leaves(scope,expr)
      throw :blocked,:context_value unless terms.all? do |leaf|
        ExitSlice::Param===leaf || leaf==:nil || (leaf.respond_to?(:type) && ProductCallers::TYPES.key?(leaf.type))
      end
      result = super
      @trace << :lexical
      result
    end
  end
end
