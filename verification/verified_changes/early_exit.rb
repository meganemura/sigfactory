# frozen_string_literal: true

module VerifiedChanges
  module EarlyExit
    # A nil environment denotes a path that left the method. Never merge
    # its local variable facts into a later read on a continuing path.
    def early_result(body)
      @exits = []
      catch(:unsupported_exit) do
        plan, live = control(body, {}, true)
        return LocalInputs::ENTRY if live || @exits.empty? || plan.size > LocalInputs::LIMIT
        return LocalInputs::ENTRY unless @rules.include?(:union) || @exits.map { result_type(_1) }.uniq.one?
        type = sources_type(@exits.flat_map(&:sources))
        plan = plan.gsub(/EXIT(\d+)/) { as_type(@exits.fetch(Regexp.last_match(1).to_i), type) }
        return LocalInputs::Fact.new("(EarlyExit.close #{plan} (by decide))", true, @exits.flat_map(&:sources).uniq)
      end
      LocalInputs::ENTRY
    end

    def checked_expr(node, env)
      throw :unsupported_exit if node.breadth_first_search do |child|
        child.is_a?(Prism::ReturnNode) || child.is_a?(Prism::BreakNode)
      end
      visit(node, env)
    end

    def leave(fact)
      throw :unsupported_exit unless fact.known
      @exits << fact
      ["(EarlyExit.leave EXIT#{@exits.size - 1})", nil]
    end

    def alternatives(a, left, b, right)
      if left && right
        (left.keys | right.keys).each do |key|
          left[key] = merge(left.fetch(key, LocalInputs::ENTRY), right.fetch(key, LocalInputs::ENTRY))
        end
      end
      ["(EarlyExit.fork #{a} #{b})", left || right]
    end

    def control(node, env, tail)
      case node
      when Prism::StatementsNode
        plans = []
        node.body.each_with_index do |stmt, i|
          plan, env = control(stmt, env, tail && i == node.body.size - 1)
          plans << plan unless plan == "EarlyExit.pass"
          break unless env
        end
        [plans.reverse.reduce { |rest, first| "(EarlyExit.chain #{first} #{rest})" } || "EarlyExit.pass", env]
      when Prism::ElseNode
        control(node.statements, env, tail)
      when Prism::IfNode, Prism::UnlessNode
        checked_expr(node.predicate, env)
        other = node.is_a?(Prism::UnlessNode) ? node.else_clause : node.subsequent
        a, left = control(node.statements, env.dup, tail)
        b, right = control(other, env.dup, tail)
        alternatives(a, left, b, right)
      when Prism::CaseNode
        checked_expr(node.predicate, env) if node.predicate
        choices = node.conditions.map do |arm|
          # Short-circuit matching may skip individual when tests.
          arm.conditions.each do |test|
            throw :unsupported_exit unless writes(test).empty?
            checked_expr(test, env.dup)
          end
          control(arm.statements, env.dup, tail)
        end
        choices.reverse.reduce(control(node.else_clause, env.dup, tail)) do |rest, arm|
          alternatives(*arm, *rest)
        end
      when Prism::ReturnNode
        args = node.arguments&.arguments
        return leave(nil_fact(node.location.start_line)) if !args && @rules.include?(:union)
        throw :unsupported_exit unless args&.one? && !args.first.is_a?(Prism::SplatNode)
        leave(checked_expr(args.first, env))
      when nil
        # A missing final else produces nil, not a fallthrough to a String.
        return leave(nil_fact(@current.node.location.start_line)) if tail && @rules.include?(:union)
        throw :unsupported_exit if tail
        ["EarlyExit.pass", env]
      else
        fact = checked_expr(node, env)
        tail ? leave(fact) : ["EarlyExit.pass", env]
      end
    end
  end
end
