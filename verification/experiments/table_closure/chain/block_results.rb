# frozen_string_literal: true

require_relative "chain_results"

module Chain
  class BlockResults < ChainResults
    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| %i[block_node yield_node].include?(n.type) }
      end
    end

    def required_evidence = :block_exit

    def scalar_jump(jump)
      args = jump.arguments&.arguments || []
      return ["nil"] if args.empty?
      throw :stop,:jump_value unless args.one? && LITERALS.key?(args.first.type)
      [LITERALS.fetch(args.first.type)]
    end

    # Nested blocks own their own break/next. Loops and ensure in
    # this scope need a different transfer rule.
    def direct_parts(block)
      found = []
      stack = block.compact_child_nodes
      until stack.empty?
        node = stack.pop
        next if Prism::BlockNode===node
        found << node
        stack.concat(node.compact_child_nodes)
      end
      found
    end

    def check_block(block)
      throw :stop,:block unless Prism::BlockNode===block
      parts = direct_parts(block)
      unsupported = parts.any? do |n|
        n!=block && (ExitSlice::NEST.include?(n.type) ||
          %i[block_node while_node until_node for_node retry_node redo_node ensure_node].include?(n.type))
      end
      throw :stop,:nested_control if unsupported
      parts.grep(Prism::ReturnNode).each { |r| scalar_jump(r) }
    end

    def summarize(body,*rest)
      # The enclosing summary already collects return nodes. Their
      # values must not depend on a possibly rebound block self.
      ResponseRoute.nodes(body).grep(Prism::BlockNode).each do |b|
        ResponseRoute.nodes(b).grep(Prism::ReturnNode).each { |r| scalar_jump(r) }
      end
      super
    end

    def send_result(node,ctx)
      return super unless Prism::BlockNode===node.block
      events[@current] << :block
      check_block(node.block)
      parts = direct_parts(node.block)
      jumps = parts.grep(Prism::BreakNode).flat_map { |b| scalar_jump(b) }
      normal = super
      if !jumps.empty? || parts.any? { |n| Prism::ReturnNode===n || Prism::NextNode===n }
        @needs << :block_exit
        events[@current] << :escape
      end
      normal+jumps
    end

    def opaque_source?(id)
      return false if id.start_with?("m:") && @frame&.node&.block
      super
    end

    def block_value(frame,argument)
      prior,outer = @frame,@binding
      block = frame.node.block
      throw :stop,:missing_block unless Prism::BlockNode===block
      check_block(block)
      @frame = frame.parent
      parts = direct_parts(block)
      param = block.parameters
      name = nil
      if param
        ps = param.parameters if Prism::BlockParametersNode===param
        throw :stop,:block_parameters unless ps && ps.compact_child_nodes.one? &&
          ps.requireds.one? && Prism::RequiredParameterNode===ps.requireds.first
        name = ps.requireds.first.name
        throw :stop,:block_write if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==name }
      end
      @binding = [frame.context.last,name,argument]
      @needs << :block_exit
      events[@current] << :yield
      nexts = parts.grep(Prism::NextNode).flat_map { |n| scalar_jump(n) }
      nexts+value(block.body,frame.context)
    ensure
      @frame,@binding = prior,outer
    end

    def value(node,ctx)
      return [] if Prism::NextNode===node || Prism::BreakNode===node
      if Prism::LocalVariableReadNode===node && @binding && @binding.first.equal?(ctx.last)
        return super if node.depth.positive?
        throw :stop,:captured unless node.depth.zero? && node.name==@binding[1] && @binding.last
        return @binding.last
      end
      if Prism::YieldNode===node
        throw :stop,:external_yield unless @frame
        args = node.arguments&.arguments || []
        arg = if args.empty?
                ["nil"]
              elsif args.one? && LITERALS.key?(args.first.type)
                [LITERALS.fetch(args.first.type)]
              end
        return block_value(@frame,arg)
      end
      super
    end

    def invoke(host,eigen,node,depth)
      if !eigen && Prism::BlockNode===node.block && !node.arguments && %i[tap then yield_self].include?(node.name)
        owner,side,info = lookup(host,false,node.name.to_s)
        original = node.name==:tap ? "tap" : "then"
        if owner=="Kernel" && !side && Array===info && info.first=="<internal:kernel>" && info[2]==original
          throw :stop,:generic unless Graph.exact?("::#{host}")
          @needs.merge(%i[fixed_definitions block_exit])
          return ["::#{host}"] if node.name==:tap
          return block_value(Frame.new(node,@caller,@frame),["::#{host}"])
        end
      end
      super
    end
  end
end
