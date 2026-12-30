# frozen_string_literal: true

require_relative "exception_results"
require_relative "writer_packets"

module Chain
  class AbruptCallees < ExceptionResults
    def self.screen?(node) = Prism::CallNode===node
    def required_evidence = :abrupt_callee

    def eligible?(id)
      super
      @model.graph.rows.fetch(id,[]).any? { |edge| edge.stop==:call_result }
    end

    # Analyze an exact self-send in the caller's runtime host. Only a
    # completed proof with neither explicit returns nor fallthrough counts.
    def abrupt?(node,ctx)
      return false unless Prism::CallNode===node && !node.block && !node.safe_navigation? && !node.attribute_write?
      return false if node.receiver && !(Prism::SelfNode===node.receiver)
      return false if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      _,host,side,depth = ctx
      return false if ResponseRoute.nodes(ctx.last).grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).include?(node) }
      no_exit?(node,host,side,depth)
    end

    def no_exit?(node,host,side,depth)
      name = node.name.to_s
      owner,eigen,info = lookup(host,side,name)
      return false unless Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/app/app/")
      key = ["::#{owner}",eigen,name]
      hits = @targets.fetch(method_id(key),[])
      return false unless hits.one? && hits.first.last==info.first
      body = hits.first[1]
      return false unless body.location.start_line==info[1]
      events[@current] << :candidate
      @checking ||= Set.new
      signature = [host,side,key]
      return false if depth>=12 || @checking.include?(signature)
      parts = ResponseRoute.nodes(body)
      return false if parts.any? { |n| n!=body && (ExitSlice::NEST.include?(n.type) ||
        %i[retry_node redo_node block_node yield_node].include?(n.type)) }
      return false if parts.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
      return false if body.parameters && ResponseRoute.nodes(body.parameters).any? { |n| Prism::ReturnNode===n }
      @checking << signature
      saved = @needs
      begin
        @needs = Set.new
        result = catch(:stop) { walk(body.body,[key,host,side,depth+1,body]) }
        return false unless Paths===result && result.returns.empty? && result.tails.empty?
        saved.merge(@needs).merge(%i[fixed_definitions abrupt_callee])
        events[@current] << :proved
        true
      ensure
        @needs = saved
        @checking.delete(signature)
      end
    end

    # Explicit receivers have already been split by ChainResults. Drop
    # only the individual verified host, keeping all other union arms.
    def invoke(host,eigen,node,depth)
      if node.receiver && !(Prism::SelfNode===node.receiver) && !node.block &&
          !node.safe_navigation? && !node.attribute_write? && node.name!=:method_missing &&
          !Requirements::REFLECTION.include?(node.name) && no_exit?(node,host,eigen,depth)
        return []
      end
      super
    end

    def bottom?(call,ctx) = super || abrupt?(call,ctx)

    def value(node,ctx)
      return [] if Prism::CallNode===node && abrupt?(node,ctx)
      super
    end

    # A separate checker only proves non-return. It supplies no value
    # type or fee and cannot turn a bottom-only RHS into a field type.
    class Fields < WriterPackets
      def index(root,pins)
        @checker = AbruptCallees.new({"modules"=>@modules,"constants"=>@constants.to_a},@late).index(root,pins)
        super
      end

      def collect(id)
        throw :stop,:outside unless @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:call_result }
        result = super
        throw :stop,:unused unless @needs.include?(:abrupt_callee)
        result
      end

      def invoke(host,eigen,node,depth)
        if node.receiver && !(Prism::SelfNode===node.receiver) && !node.block &&
            !node.safe_navigation? && !node.attribute_write? && node.name!=:method_missing &&
            !Requirements::REFLECTION.include?(node.name) &&
            @checker.check_host(node,host,eigen,depth,@current,@events,@needs)
          return []
        end
        super
      end

      def value(node,ctx)
        return [] if Prism::CallNode===node && @checker.check_rhs(node,ctx,@current,@events,@needs)
        super
      end
    end

    def check_host(node,host,eigen,depth,id,log,needs)
      @current,@events,@needs = id,log,needs
      no_exit?(node,host,eigen,depth)
    end

    def check_rhs(node,ctx,id,log,needs)
      @current,@events,@needs = id,log,needs
      abrupt?(node,ctx)
    end
  end
end
