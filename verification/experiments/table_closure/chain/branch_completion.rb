# frozen_string_literal: true

require_relative "contract_completion"

module Chain
  # Branches need complete normal bounds, but none must be literal.
  # Preserve nil as a real exit even alongside an explicit return.
  class BranchCompletion < ContractCompletion
    def required_evidence = :branch_completion
    def completion_evidence = :multiple_exits

    def walk(node,ctx)
      paths = if Prism::CaseNode===node
                plain(node.predicate,ctx)
                arms = node.conditions.map do |arm|
                  arm.conditions.each { |test| plain(test,ctx) }
                  walk(arm.statements,ctx)
                end
                join(arms+[walk(node.else_clause,ctx)])
              else
                super
              end
      if ctx[3].zero? && node.equal?(ctx.last.body)
        size = (paths.returns+paths.tails).uniq.size + @escapes.size
        if size==1 && @escapes.empty?
          leaf = (paths.returns+paths.tails).first
          if Prism::LocalVariableReadNode===leaf
            flow = @flows[ctx.last] ||= OrderedSlice.analyze(ctx.last)
            origins = flow&.values&.fetch(leaf,nil)
            if origins && !origins.include?(:unknown) && origins.size>1
              events[@current] << :joined_local
              size = origins.size
            end
          end
        end
        throw :stop,:single_exit unless size>1
        @needs.merge([required_evidence,completion_evidence])
        events[@current] << :multiple
      end
      paths
    end

    def invoke(host,eigen,node,depth)
      return super unless depth.zero? && !@demand && !node.block && !node.attribute_write? &&
        !NONLOCAL.include?(node.name) && !Requirements::REFLECTION.include?(node.name) &&
        !%i[send public_send __send__ method_missing new initialize].include?(node.name)
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      result = catch(:stop) { super }
      return result if Array===result && !result.empty? && result.all? { |t| complete?(t) }
      @needs,@sources,@used = snapshot
      events[@current] << :branch_provider
      terms = bound(node,host,eigen)
      @needs << :universal_return
      @needs << :external_coverage if terms.any? { |t| t.id.start_with?("external:") }
      terms
    end
  end
end
