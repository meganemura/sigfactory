# frozen_string_literal: true

module VerifiedChanges
  class BehavioralDiff
    def self.guard_return(node)
      case node
      when Prism::IfNode then return if node.subsequent
      when Prism::UnlessNode then return if node.else_clause
      else return
      end
      arm = node.statements&.body
      arm.first if arm&.one? && arm.first.is_a?(Prism::ReturnNode)
    end

    def return_value(node, param, stack)
      args = node.arguments&.arguments || []
      return [:literal, nil] if args.empty?
      raise Unknown, "multiple return values" unless args.one?
      expr(args.first, param, stack)
    end

    # Only the outer method sequence can transfer control to its caller.
    def sequence(nodes, param, stack)
      raise Unknown, "too many guards" if nodes.size > 64
      guards = nodes[0...-1].map do |node|
        ret = self.class.guard_return(node)
        raise Unknown, "unsupported preceding statement" unless ret
        [expr(node.predicate, param, stack), node.is_a?(Prism::IfNode), return_value(ret, param, stack)]
      end
      last = nodes.last
      tail = last.is_a?(Prism::ReturnNode) ? return_value(last, param, stack) : expr(last, param, stack)
      guards.empty? ? tail : [:guards, guards, tail]
    end
  end
end
