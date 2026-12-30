# frozen_string_literal: true

require_relative "collection_results"

module Chain
  class YieldBindings < CollectionResults
    def self.candidate?(body)
      ResponseRoute.nodes(body).grep(Prism::BlockNode).any? do |block|
        ResponseRoute.nodes(block).any? { |n| Prism::LocalVariableReadNode===n || Prism::ItLocalVariableReadNode===n }
      end
    end

    def eligible?(id)
      @current = id
      @screening = false
      @events ||= {}
      @events[id] = []
      @targets.fetch(id,[]).any? { |_,body,_| self.class.candidate?(body) }
    end

    def required_evidence = :lexical_block

    def formals(block,count)
      params = block.parameters
      case params
      when nil then []
      when Prism::ItParametersNode then [:it]
      when Prism::NumberedParametersNode
        throw :stop,:auto_unpack if count==1 && params.maximum>1
        (1..params.maximum).map { |i| :"_#{i}" }
      when Prism::BlockParametersNode
        ps = params.parameters
        throw :stop,:block_locals unless params.locals.empty? && ps
        throw :stop,:block_shape unless ps.compact_child_nodes.all? { |n| Prism::RequiredParameterNode===n }
        throw :stop,:auto_unpack if count==1 && ps.requireds.size>1
        ps.requireds.map(&:name)
      else throw :stop,:block_shape
      end
    end

    def bind_yield(frame,columns)
      old_frame,old_scope = @frame,@scope
      block = frame.node.block
      throw :stop,:missing_block unless Prism::BlockNode===block
      check_block(block)
      names = formals(block,columns.size)
      throw :stop,:duplicate unless names.uniq.size==names.size
      parts = ResponseRoute.nodes(block)
      throw :stop,:reflection if parts.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
      throw :stop,:block_write if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }
      throw :stop,:nested_scope if parts.grep(Prism::BlockNode).size>1
      @frame = frame.parent
      values = names.each_with_index.to_h { |name,i| [name,columns.fetch(i,["nil"])] }
      @scope = [frame.context.last,values]
      events[@current] << :bound
      @needs << :block_exit
      jumps = direct_parts(block).grep(Prism::NextNode).flat_map do |jump|
        args = jump.arguments&.arguments || []
        throw :stop,:next_shape if args.size>1 || Prism::SplatNode===args.first
        value(args.first,frame.context)
      end
      jumps+value(block.body,frame.context)
    ensure
      @frame,@scope = old_frame,old_scope
    end

    def block_value(frame,argument)
      bind_yield(frame,[argument])
    end

    def value(node,ctx)
      if Prism::YieldNode===node
        throw :stop,:external_yield unless @frame
        args = node.arguments&.arguments || []
        throw :stop,:yield_shape if args.any? { |arg| Prism::SplatNode===arg || Prism::KeywordHashNode===arg || Prism::ForwardingArgumentsNode===arg }
        return bind_yield(@frame,args.map { |arg| value(arg,ctx) })
      end
      if @scope && @scope.first.equal?(ctx.last) &&
          (Prism::ItLocalVariableReadNode===node || Prism::LocalVariableReadNode===node)
        @needs << :lexical_block
        if Prism::LocalVariableReadNode===node && node.depth.positive?
          throw :stop,:nested_capture unless node.depth==1
          events[@current] << :capture
          return captured(node,ctx)
        end
        name = Prism::ItLocalVariableReadNode===node ? :it : node.name
        events[@current] << :argument
        return @scope.last.fetch(name) { throw :stop,:unbound }
      end
      super
    end

    def captured(node,ctx)
      # A closure can run after subsequent statements. ExitSlice checks
      # all later assignments and writes through other closures.
      body = ctx.last
      flow = @flows[body] ||= ExitSlice.analyze(body)
      origins = flow&.values&.fetch(node,nil)
      throw :stop,:capture_flow unless origins && !origins.empty?
      old = @scope
      begin
        @scope = nil
        origins.flat_map do |origin|
          case origin
          when ExitSlice::Param then incoming(origin.name,ctx)
          when :unknown then throw :stop,:capture_write
          when :nil then ["nil"]
          else
            terms = value(origin,ctx)
            throw :stop,:mutable_capture if terms.any? { |term| @built.include?(term) }
            terms
          end
        end
      ensure
        @scope = old
      end
    end
  end
end
