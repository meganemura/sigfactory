# frozen_string_literal: true

require_relative "yielding_contexts"

module Chain
  class CompleteExits < YieldingContexts
    attr_reader :branch_checks

    def alternatives(node)
      case node
      when Prism::StatementsNode then alternatives(node.body.last)
      when Prism::ParenthesesNode then alternatives(node.body)
      when Prism::ElseNode then alternatives(node.statements)
      when Prism::IfNode then alternatives(node.statements) + alternatives(node.subsequent)
      when Prism::UnlessNode then alternatives(node.statements) + alternatives(node.else_clause)
      when Prism::CaseNode
        node.conditions.flat_map { |arm| alternatives(arm.statements) } + alternatives(node.else_clause)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :unknown if args.size > 1
        alternatives(args.first)
      else [node]
      end
    end

    def branch_inputs(d,key,graph)
      return unless Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d)
      return if nodes.any? do |n|
        (n != d && %i[def_node class_node module_node singleton_class_node block_node lambda_node
          rescue_node ensure_node retry_node redo_node break_node].include?(n.type)) ||
          (Prism::CallNode === n && %i[binding eval local_variable_set instance_variable_set].include?(n.name))
      end
      id = method_id(key)
      catch(:unknown) do
        leaves = (nodes.grep(Prism::ReturnNode) + [d.body]).flat_map { |n| alternatives(n) }.uniq
        throw :unknown unless leaves.size > 1
        @needs = Set[:fixed_definitions,:body_identity,:ordinary_control,:exit_coverage]
        @signatures = []
        leaves.map do |expr|
          literal = expr ? LITERALS[expr.type] : "nil"
          next [nil,literal] if literal
          throw :unknown unless Prism::CallNode === expr && @contexts.key?(expr)
          throw :unknown if expr.block || expr.attribute_write? || expr.safe_navigation? ||
            %i[initialize method_missing send public_send __send__ eval].include?(expr.name)
          dest, = if expr.receiver
                    context_target(expr,@locations)
                  else
                    resolve(expr,key,@locations)
                  end
          throw :unknown unless dest
          source = method_id(dest)
          throw :unknown if source == id || !graph.rows.key?(source)
          [source,nil]
        end
      end
    end

    def apply(row,tree,locations,rbs)
      graph,*rest = super
      @branch_checks = {}
      defs.each do |key,ds|
        next unless ds.one? && key.last != "initialize"
        id = method_id(key)
        gates,paths = graph.rows.fetch(id,[]).partition { |e| e.kind == :gate }
        next unless paths.any? { |e| e.stop == :receiver } && paths.all? { |e| e.kind == :return }
        next unless gates.any? && gates.all? { |e| e.source.start_with?("review:[") && JSON.parse(e.source.delete_prefix("review:")).first == id }
        @branch_checks[id] = :unknown
        @rbs = rbs
        inputs = branch_inputs(ds.first,key,graph)
        next unless inputs && inputs.any?(&:first)
        needs = (@needs.to_a | paths.flat_map(&:requires)) - [:free_result]
        graph.rows[id] = inputs.uniq.map { |source,literal| Edge.new(:return,source,literal,nil,needs,nil) }
        contracts[id] = @signatures unless @signatures.empty?
        @branch_checks[id] = :linked
      end
      [graph,*rest]
    end
  end
end
