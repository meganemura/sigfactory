# frozen_string_literal: true

require_relative "branch_reviews"
require_relative "constant_results"

module Chain
  class ExplicitReviews < BranchReviews
    include ConstantResolution

    def review_evidence
      %i[fixed_definitions host_coverage explicit_review constant_identity] + (@constructed ? [:ordinary_new] : [])
    end

    def certify_branch(...)
      @constructed = false
      super
    end
    def receiver_allowed?(call) = call.receiver && !call.receiver.is_a?(Prism::SelfNode)

    def verify_call(key,d,path,call,edge,eigen:false)
      owner = key.first.delete_prefix("::")
      return :caller unless lookup(owner,eigen,key.last)==[owner,eigen,[path,d.location.start_line,key.last]]
      expr = call.receiver
      instance = Prism::CallNode===expr
      if instance
        return :expression unless expr.name==:new && !expr.safe_navigation? && !expr.block
        expr = expr.receiver
      end
      return :receiver_kind unless Prism::ConstantReadNode===expr || Prism::ConstantPathNode===expr
      target = resolve_constant(expr,owner)
      unless target
        parts = expr.slice.delete_prefix("::").split("::")
        return :constant_write if parts.any? { |part| @unstable.include?(part) }
        return :lexical unless expr.slice.start_with?("::") || @scopes&.dig(expr)&.first==owner
        return :constant
      end
      if instance
        return :constructor unless @modules.dig(target,"class") && lookup(target,true,"new")==["Class",false,0]
        @constructed = true
      end
      verify_destination(target,!instance,call.name.to_s,edge)
    end
  end
end
