# frozen_string_literal: true

require_relative "yield_bindings"
require_relative "active_bodies"
require_relative "ordered_slice"

module Chain
  class YieldRelays < YieldBindings
    include ActiveBodies
    include OrderedSlice::Reads

    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :yield_relay

    def lexical_frame(frame)
      while frame && @relays&.key?(frame.node)
        frame = @relays.fetch(frame.node)
      end
      frame
    end

    def bind_yield(frame,columns)
      @needs << :yield_relay
      super(lexical_frame(frame),columns)
    end

    def send_result(node,ctx)
      body = ctx.last
      name = body.parameters&.block&.name
      return super unless name && @frame && Prism::BlockNode===@frame.node.block
      pass = Prism::BlockArgumentNode===node.block
      expr = pass ? node.block.expression : node.receiver
      return super unless Prism::LocalVariableReadNode===expr && expr.depth.zero? && expr.name==name
      events[@current] << :relay_attempt
      parts = ResponseRoute.nodes(body)
      throw :stop,:reassigned if parts.any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==name }
      throw :stop,:escape if parts.grep(Prism::LocalVariableReadNode).any? { |n| n.name==name && !n.equal?(expr) }
      throw :stop,:nested if parts.any? { |n| Prism::BlockNode===n }
      throw :stop,:escape if ResponseRoute.nodes(@frame.node.block).any? { |n| %i[break_node return_node redo_node retry_node].include?(n.type) }
      throw :stop,:shape if node.safe_navigation? || node.attribute_write?
      @needs.merge(%i[yield_relay fixed_definitions])
      if pass
        throw :stop,:builder if node.receiver && BUILDERS.include?(node.name)
        events[@current] << :explicit_relay if node.receiver
        copy = node.copy(block:@frame.node.block)
        @relays ||= {}.compare_by_identity
        @relays[copy] = @frame
        events[@current] << :forwarded_block
        return super(copy,ctx)
      end
      throw :stop,:primitive unless node.name==:call && !node.block && lookup("Proc",false,"call")==["Proc",false,0]
      args = node.arguments&.arguments || []
      throw :stop,:shape if args.any? { |n| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(n.type) }
      events[@current] << :proc_call
      bind_yield(@frame,args.map { |n| value(n,ctx) })
    end
  end
end
