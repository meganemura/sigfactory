# frozen_string_literal: true

require_relative "block_results"

module Chain
  # Keep explicit method returns apart from expressions that can
  # finish normally. An ensure value is discarded on fallthrough.
  class ExceptionResults < BlockResults
    NONLOCAL = %i[raise fail throw exit exit! abort].freeze
    Paths = Data.define(:returns,:tails)

    def self.screen?(n)
      %i[rescue_node rescue_modifier_node ensure_node].include?(n.type) ||
        (Prism::CallNode===n && NONLOCAL.include?(n.name))
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| self.class.screen?(n) }
      end
    end

    def required_evidence = :exception_exit

    def bottom?(call,ctx)
      return false unless Prism::CallNode===call && NONLOCAL.include?(call.name)
      return false if call.block || call.safe_navigation?
      return false if call.receiver && !call.receiver.is_a?(Prism::SelfNode)
      return false unless lookup(ctx[1],ctx[2],call.name.to_s)==["Kernel",false,0]
      @needs.merge(%i[exception_exit fixed_definitions])
      events[@current] << :kernel
      true
    end

    def join(paths)
      Paths.new(paths.flat_map(&:returns),paths.flat_map(&:tails))
    end

    def plain(node,ctx)
      return Paths.new([], [nil]) unless node
      parts = ResponseRoute.nodes(node)
      throw :stop,:embedded_return if parts.any? { |p| Prism::ReturnNode===p }
      Paths.new([],bottom?(node,ctx) ? [] : [node])
    end

    def walk(node,ctx)
      case node
      when Prism::StatementsNode
        seq = Paths.new([], [nil])
        node.body.each do |child|
          break if seq.tails.empty?
          step = walk(child,ctx)
          seq = Paths.new(seq.returns+step.returns,step.tails)
        end
        seq
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :stop,:tuple if args.size>1 || Prism::SplatNode===args.first
        expr = walk(args.first,ctx)
        Paths.new(expr.returns+expr.tails,[])
      when Prism::ParenthesesNode then walk(node.body,ctx)
      when Prism::ElseNode then walk(node.statements,ctx)
      when Prism::IfNode,Prism::UnlessNode
        test = plain(node.predicate,ctx)
        return test if test.tails.empty?
        other = Prism::IfNode===node ? node.subsequent : node.else_clause
        join([walk(node.statements,ctx),walk(other,ctx)])
      when Prism::BeginNode
        ensure_path = walk(node.ensure_clause&.statements,ctx)
        if ensure_path.tails.empty?
          @needs << :exception_exit
          events[@current] << :override
          return ensure_path
        end
        primary = walk(node.statements,ctx)
        if node.else_clause && !primary.tails.empty?
          alt = walk(node.else_clause,ctx)
          primary = Paths.new(primary.returns+alt.returns,alt.tails)
        end
        paths = [primary,Paths.new(ensure_path.returns,[])]
        rescue_arm = node.rescue_clause
        while rescue_arm
          rescue_arm.exceptions.each { |e| plain(e,ctx) }
          paths << walk(rescue_arm.statements,ctx)
          rescue_arm = rescue_arm.subsequent
        end
        join(paths)
      when Prism::RescueModifierNode
        join([walk(node.expression,ctx),walk(node.rescue_expression,ctx)])
      else plain(node,ctx)
      end
    end

    def summarize(body,key,host,eigen,depth)
      return super unless ResponseRoute.nodes(body).any? { |n| self.class.screen?(n) }
      throw :stop,:recursion if depth>10
      parts = ResponseRoute.nodes(body)
      throw :stop,:nested if parts.any? { |n| n!=body && (ExitSlice::NEST.include?(n.type) || n.type==:retry_node) }
      throw :stop,:dynamic if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      throw :stop,:parameter_return if body.parameters && ResponseRoute.nodes(body.parameters).any? { |n| Prism::ReturnNode===n }
      ctx = [key,host,eigen,depth,body]
      paths = walk(body.body,ctx)
      (paths.returns+paths.tails).uniq.flat_map { |n| value(n,ctx) }.uniq
    end
  end
end
