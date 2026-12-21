# frozen_string_literal: true

require_relative "predicate_operand"

module PredicateLocal
  def self.classify(defs)
    return :missing if defs.empty?
    return :ambiguous unless defs.one?
    method = defs.first
    return :parameters if method.parameters
    body = method.body
    return :complex unless body.is_a?(Prism::StatementsNode) && body.body.one?
    expr = body.body.first
    case expr
    when Prism::ForwardingSuperNode then expr.block ? :block : :delegate
    when Prism::OrNode
      expr.left.is_a?(Prism::InstanceVariableReadNode) && expr.right.is_a?(Prism::ForwardingSuperNode) && !expr.right.block ? :fallback : :other_or
    when Prism::CallNode then PredicateOperand.kind(expr)
    else expr.type
    end
  end

  def self.count(sources)
    reasons = []
    names = Hash.new(0)
    sources.each do |source|
      tree = Prism.parse(source)
      raise "parse failed" unless tree.success?
      ConstructorParent.walk([tree.value]).grep(Prism::DefNode).each { |m| names[m.name] += 1 unless m.receiver }
    end
    PredicateBodies.count(sources) do |root, index, owner|
      next unless root.is_a?(Prism::AndNode) || root.is_a?(Prism::OrNode)
      PredicateTree.lower(root, []) do |leaf|
        next unless PredicateOperand.kind(leaf) == :implicit
        reason = classify(index.fetch(leaf.name, []))
        if reason == :missing
          reason = case names[leaf.name]
          when 0 then :no_def_name
          when 1 then :one_elsewhere
          else :multiple_elsewhere
          end
        end
        yield leaf, reason, owner if block_given?
        reasons << reason
      end
    end
    reasons.tally
  end
end

ConstructorParent.run(ARGV) { PredicateLocal.count(_1) } if $PROGRAM_NAME == __FILE__
