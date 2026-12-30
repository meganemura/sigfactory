# frozen_string_literal: true

require_relative "collection_results"

module Chain
  # No receiver identity test can exclude mutation through a hidden
  # alias. Check all reachable bodies for effects independently of the
  # value transfer, including discarded expressions and branch tests.
  class EffectResults < CollectionResults
    READERS = {
      "String"=>%i[size length bytesize empty?],
      "Array"=>%i[size length empty?],
      "Hash"=>%i[size length empty?],
      "Integer"=>%i[odd? even?],
      "NilClass"=>[:nil?],"Kernel"=>[:nil?]
    }.freeze

    def self.candidate?(n)
      Prism::BlockNode===n && ResponseRoute.nodes(n).any? { |p| Prism::CallNode===p }
    end

    def required_evidence = :callback_effect
    def block_value(frame,argument)
      block = frame.node.block
      params = block.parameters
      name = :it if Prism::ItParametersNode===params
      name = :_1 if Prism::NumberedParametersNode===params && params.maximum==1
      return super unless name
      previous,outer = @frame,@binding
      begin
        check_block(block)
        throw :stop,:implicit_control if direct_parts(block).any? { |n| %i[break_node next_node return_node].include?(n.type) }
        @frame = frame.parent
        @binding = [frame.context.last,name,argument]
        value(block.body,frame.context)
      ensure
        @frame,@binding = previous,outer
      end
    end

    def value(node,ctx)
      if Prism::ItLocalVariableReadNode===node && @binding && @binding.first.equal?(ctx.last) && @binding[1]==:it
        throw :stop,:unknown_argument unless @binding.last
        return @binding.last
      end
      super
    end


    def verify_callback(node,ctx,parts,fresh)
      events[@current] << :callback
      throw :stop,:no_callback_call unless parts.any? { |n| Prism::CallNode===n }
      throw :stop,:callback_control if parts.any? { |n| %i[next_node break_node return_node].include?(n.type) }
      params = node.block.parameters
      name = nil
      if Prism::ItParametersNode===params
        name = :it
      elsif Prism::NumberedParametersNode===params && params.maximum==1
        name = :_1
      elsif params
        ps = params.parameters if Prism::BlockParametersNode===params
        throw :stop,:callback_parameters unless ps && ps.requireds.one? && ps.compact_child_nodes.one? &&
          Prism::RequiredParameterNode===ps.requireds.first && params.locals.empty?
        name = ps.requireds.first.name
      end
      # Run the check even before resolving the element. A call on the
      # yielded value must wait for the second, host-specific pass.
      @effect_steps = 0
      status = catch(:stop) { effect(node.block.body,ctx[1],ctx[2],name,[:unknown],[]) }
      events[@current] << (Array===status ? :independent_effect : status)
      input = members(value(node.receiver,ctx))
      events[@current] << :elements
      @effect_steps = 0
      effect(node.block.body,ctx[1],ctx[2],name,input,[])
      @needs.merge(%i[callback_effect fixed_definitions])
      events[@current] << :read_only
    end

    def effect(node,host,side,name,input,path)
      @effect_steps += 1
      throw :stop,:effect_limit if @effect_steps>300 || path.size>10
      return ["nil"] unless node
      return [LITERALS.fetch(node.type)] if LITERALS.key?(node.type)
      case node
      when Prism::StatementsNode,Prism::ParenthesesNode,Prism::ElseNode
        result = ["nil"]
        node.compact_child_nodes.each { |n| result = effect(n,host,side,name,input,path) }
        result
      when Prism::IfNode,Prism::UnlessNode
        effect(node.predicate,host,side,name,input,path)
        other = Prism::IfNode===node ? node.subsequent : node.else_clause
        [node.statements,other].flat_map { |n| effect(n,host,side,name,input,path) }.uniq
      when Prism::AndNode,Prism::OrNode
        [node.left,node.right].flat_map { |n| effect(n,host,side,name,input,path) }.uniq
      when Prism::ItLocalVariableReadNode
        throw :stop,:captured_alias unless name==:it
        input
      when Prism::LocalVariableReadNode
        return input.fetch(node.name) { throw :stop,:captured_alias } if Hash===input && node.depth.zero?
        throw :stop,:captured_alias unless name && node.name==name && node.depth.zero?
        input
      when Prism::InstanceVariableReadNode
        # Reading is allowed. Dispatch through the unreadable value isn't.
        [:unknown]
      when Prism::CallNode
        throw :stop,:effect_send if node.block || node.attribute_write? ||
          node.safe_navigation? || Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
        args = (node.arguments&.arguments || []).map do |arg|
          throw :stop,:effect_shape if Prism::SplatNode===arg || Prism::ForwardingArgumentsNode===arg || Prism::KeywordHashNode===arg
          effect(arg,host,side,name,input,path)
        end
        if !node.receiver || Prism::SelfNode===node.receiver
          return effect_body(host,side,node.name,path,args)
        end
        values = effect(node.receiver,host,side,name,input,path)
        values.flat_map do |type|
          throw :stop,:effect_unknown unless String===type
          names = {"nil"=>["NilClass"],"true"=>["TrueClass"],"false"=>["FalseClass"],
                   "bool"=>%w[TrueClass FalseClass]}.fetch(type,[type.delete_prefix("::")])
          names.flat_map do |klass|
            hosts = @hosts.fetch(klass,[])
            throw :stop,:effect_host if hosts.empty?
            hosts.flat_map { |h| effect_body(h,false,node.name,path,args) }
          end
        end.uniq
      else throw :stop,:effect_expression
      end
    end

    def effect_body(host,side,msg,path,args)
      owner,eigen,info = lookup(host,side,msg.to_s)
      if args.empty? && info==0 && !eigen && READERS.fetch(owner,[]).include?(msg)
        return %i[size length bytesize].include?(msg) ? ["::Integer"] : ["bool"]
      end
      throw :stop,:effect_implementation unless Array===info && info[2]==msg.to_s
      key = ["::#{owner}",eigen,msg.to_s]
      bodies = @targets.fetch(method_id(key),[])
      throw :stop,:effect_definition unless bodies.one? && bodies.first.last==info.first
      body = bodies.first[1]
      throw :stop,:effect_definition unless body.location.start_line==info[1]
      params = body.parameters&.compact_child_nodes || []
      throw :stop,:effect_default unless params.size==args.size && params.all? { |p| Prism::RequiredParameterNode===p }
      names = params.map(&:name)
      throw :stop,:effect_shape unless names.uniq.size==names.size
      throw :stop,:effect_cycle if path.include?(body)
      effect(body.body,host,side,nil,names.zip(args).to_h,path+[body])
    end
  end
end
