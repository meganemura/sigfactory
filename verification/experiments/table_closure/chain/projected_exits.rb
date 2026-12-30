# frozen_string_literal: true

require_relative "split_exits"

module Chain
  class ProjectedExits < SplitExits
    Projection = Data.define(:leaf,:truth)

    def required_evidence = :projected_exit
    def provider_evidence = required_evidence

    def project(term,truth)
      if Projection===term
        return term if term.truth==truth
        return :impossible
      end
      Projection.new(term,truth)
    end

    # Left returns bypass the operator. Only its normal value is
    # filtered. Never discard a right-hand explicit return.
    def guarded_read(node,ctx)
      return unless Prism::IfNode===node && Prism::StatementsNode===node.statements && node.statements.body.one?
      read = node.statements.body.first
      return unless Prism::LocalVariableReadNode===read && read.depth.zero?
      test = node.predicate
      loop do
        if Prism::AndNode===test
          test = test.right
        elsif Prism::ParenthesesNode===test && Prism::StatementsNode===test.body && test.body.body.one?
          test = test.body.body.first
        else
          break
        end
      end
      return unless Prism::LocalVariableWriteNode===test && test.depth.zero? && test.name==read.name
      return unless Prism::CallNode===test.value && !test.value.block
      return if ResponseRoute.nodes(ctx.last).any? do |n|
        n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==read.name && n!=test
      end
      events[@current] << :guarded_read
      @needs << :guarded_assignment
      Paths.new([], [Projection.new(test.value,true)])
    end

    def walk(node,ctx)

      if Prism::AndNode===node || Prism::OrNode===node
        left = walk(node.left,ctx)
        return left if left.tails.empty?
        truth = Prism::OrNode===node
        events[@current] << (truth ? :or_exit : :and_exit)
        selected = left.tails.map { |v| project(v,truth) } - [:impossible]
        literal = node.left.type
        if LITERALS.key?(literal) && truth==(!%i[false_node nil_node].include?(literal))
          return Paths.new(left.returns,selected)
        end
        right = walk(node.right,ctx)
        return Paths.new(left.returns+right.returns,selected+right.tails)
      end
      if Prism::IfNode===node || Prism::UnlessNode===node
        events[@current] << :branch
        if (taken = guarded_read(node,ctx))
          plain(node.predicate,ctx)
          return join([taken,walk(node.subsequent,ctx)])
        end

        if LITERALS.key?(node.predicate.type)
          positive = !%i[false_node nil_node].include?(node.predicate.type)
          positive = !positive if Prism::UnlessNode===node
          other = Prism::IfNode===node ? node.subsequent : node.else_clause
          return walk(positive ? node.statements : other,ctx)
        end
      end
      events[@current] << :rescue if Prism::RescueModifierNode===node || (Prism::BeginNode===node && node.rescue_clause)
      super
    end

    def leaf_terms(expr,ctx)
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      result = catch(:stop) { value(expr,ctx) }
      return result if Array===result && result.any? && result.all? { |t| complete?(t) }
      @needs,@sources,@used = snapshot
      throw :stop,:incomplete if Array===result
      throw :stop,result unless Prism::CallNode===expr
      throw :stop,:dynamic if Requirements::REFLECTION.include?(expr.name) ||
        %i[send public_send __send__ new initialize].include?(expr.name)
      residual(expr,ctx)
    end

    # A branch may converge before the syntactic exit, e.g. a final
    # read after two assignments. Keep every reaching source, including
    # the unassigned path, and decline any opaque capture.
    def expand_local(leaf,ctx)
      return [leaf] unless Prism::LocalVariableReadNode===leaf ||
        Prism::LocalVariableOrWriteNode===leaf || Prism::LocalVariableAndWriteNode===leaf
      flow = @flows[ctx.last] ||= OrderedSlice.analyze(ctx.last)
      origins = flow&.values&.fetch(leaf,nil)
      return [leaf] unless origins && origins.size>1
      throw :stop,:unknown_local if origins.include?(:unknown) || origins.include?(leaf)
      events[@current] << :local_join
      @needs << :ordered_slice
      origins.map { |origin| origin==:nil ? nil : origin }
    end

    def exit_terms(leaves,ctx)
      leaves = leaves.flat_map { |leaf| expand_local(leaf,ctx) }.uniq

      throw :stop,:single unless leaves.size>1 || leaves.any? { |v| Projection===v }
      @needs << :projected_exit
      events[@current] << :join
      leaves.flat_map do |leaf|
        next incoming(leaf.name,ctx) if ExitSlice::Param===leaf
        next leaf_terms(leaf,ctx) unless Projection===leaf
        expr = leaf.leaf
        if leaf.truth
          # A paid bound may include false/nil. Keep that overapproximation
          # intact; losing its unknown truthy part would be unsound.
          terms = leaf_terms(expr,ctx)
          events[@current] << :symbolic_left if terms.any? { |t| Slot===t }
          (terms - %w[false nil ::FalseClass ::NilClass]).map { |t| t=="bool" ? "true" : t }
        elsif expr.nil? || LITERALS.key?(expr.type)
          value(expr,ctx) & %w[false nil]
        else
          @needs << :falsey_projection
          %w[false nil]
        end
      end.uniq
    end
  end
end
