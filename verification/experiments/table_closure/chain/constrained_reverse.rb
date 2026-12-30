# frozen_string_literal: true

require_relative "product_reverse"

module Chain
  class ConstrainedReverse < ProductReverse
    attr_reader :events
    def result_for(entry,call,type)
      answer = super
      return answer if answer || call.block || !@rbs
      info = entry.last
      return unless Array===info && info.first.to_s.start_with?("/runbox/gems/") && info[2]==call.name.to_s
      pin = @rbs.pinned_source(info.first)
      return unless Array===pin
      proof = []
      result = gem_literal(pin.last,info[1],info[2],call:call,receiver:type) do |target,inner|
        nested_gem_exit(target,inner,proof)
      end
      events[@current] << (Set===result ? :gem_exit : result)
      return unless Set===result && !result.empty? && result.all? { |t| Graph.exact?(t) }
      @needs.merge(%i[pinned_gem_body body_identity ordinary_control exit_coverage])
      [:rbs,result,proof]
    end


    def candidates(model,paths)
      super
      @events = {}
      model.targets.filter_map do |id|
        next if model.missing.include?(id) || !model.requirements[id].empty?
        next unless model.graph.rows.fetch(id,[]).filter_map(&:stop).first==:receiver
        @events[id] = []
        [id,:direct]
      end.to_h
    end

    def reverse(call,key,id)
      @current = id
      return unless Prism::CallNode===call && call.receiver && defs.fetch(key,[]).one?
      body = defs[key].first
      return unless ResponseRoute.nodes(body).include?(call)
      events[id] << (@index.fetch(call.name.to_s,[]).empty? ? :absent : :indexed)
      result = super
      return unless result && @needs.include?(:receiver_constraint)
      @needs.delete(:rbs) if @signatures.empty?
      result
    end

    def guarded_class(expr)
      return unless Prism::ConstantReadNode===expr || Prism::ConstantPathNode===expr
      type = seed(expr,@key)
      return unless type&.start_with?("singleton(::")
      name = type.delete_prefix("singleton(::").delete_suffix(")")
      return unless lookup(name,true,"===")==["Module",false,0]
      "::#{name}"
    end

    def same_read?(node,read)
      Prism::LocalVariableReadNode===node && node.depth.zero? && node.name==read.name
    end

    def test_class(test,read)
      return unless Prism::CallNode===test && test.name==:=== && !test.safe_navigation? && !test.block
      args = test.arguments&.arguments
      guarded_class(test.receiver) if args&.one? && same_read?(args.first,read)
    end

    def contains?(part,node)
      part && ResponseRoute.nodes(part).include?(node)
    end

    def guard(read)
      return unless Prism::LocalVariableReadNode===read && read.depth.zero?
      parts = ResponseRoute.nodes(defs.fetch(@key).first)
      return if parts.any? do |n|
        %i[block_node match_write_node case_match_node].include?(n.type) ||
          (n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==read.name)
      end
      parts.each do |n|
        case n
        when Prism::IfNode,Prism::UnlessNode,Prism::AndNode
          arm = case n
                when Prism::IfNode then n.statements
                when Prism::UnlessNode then n.else_clause
                else n.right
                end
          next unless contains?(arm,read)
          type = test_class(Prism::AndNode===n ? n.left : n.predicate,read)
          return [type] if type
        when Prism::CaseNode
          next unless same_read?(n.predicate,read)
          arm = n.conditions.find { |a| contains?(a.statements,read) }
          next unless arm
          types = arm.conditions.map { |c| guarded_class(c) }
          return types if types.all? && !types.empty?
        when Prism::StatementsNode
          n.body.each do |stmt|
            break if contains?(stmt,read)
            next unless Prism::UnlessNode===stmt && !stmt.else_clause && stmt.statements&.body&.one? &&
              Prism::ReturnNode===stmt.statements.body.first
            type = test_class(stmt.predicate,read)
            return [type] if type && contains?(n,read)
          end
        end
      end
      nil
    end

    def receiver_values(node)
      if (bounds = guard(node))
        events[@current] << :guard
        @needs.merge(%i[receiver_constraint constant_identity standard_case_equality])
        return bounds.to_set
      end
      origins = @slices.fetch(@key).values[node]
      if origins && !origins.empty?
        types = origins.map do |n|
          next "nil" if n==:nil
          next unless Prism::Node===n && (LITERALS.key?(n.type) || Prism::CallNode===n)
          seed(n,@key)
        end
        if types.all?
          events[@current] << :origins
          @needs << :receiver_constraint
          @needs.merge(%i[ordinary_new constant_identity]) if origins.any? { |n| Prism::CallNode===n }
          return types.to_set
        end
      end
      throw :unknown
    end
  end
end
