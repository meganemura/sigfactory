# frozen_string_literal: true

require_relative "behavioral_diff"
require_relative "reader_contracts"

module VerifiedChanges
  # The input slot denotes the shared blank? result, never a Ruby argument.
  class SharedReader < BehavioralDiff
    def project(name, field)
      raise Unknown, "expected zero arguments" unless arity(name).zero?
      raise Unknown, "explicit reader" if methods_by_name.key?(field)
      @field = field
      @reads = 0
      term = method_expr(name)
      raise Unknown, "no predicate" if @reads.zero?
      term
    end

    def expr(node, param, stack)
      if node.is_a?(Prism::CallNode) && %i[blank? present?].include?(node.name) &&
         !node.arguments && !node.block && !node.safe_navigation?
        r = node.receiver
        if r.is_a?(Prism::CallNode) && !r.receiver && !r.arguments && !r.block && r.name == @field
          raise Unknown, "nested reader" unless stack.one?
          @reads += 1
          return node.name == :blank? ? [:input] : [:negate, [:input]]
        end
      end
      super
    end

    def self.check(before, after, name, field)
      a, b = [before, after].map { new(_1, partial: true) }
      raise Unknown, "owner changed" unless a.owner == b.owner && a.kind == b.kind
      left, right = [a, b].map { _1.project(name, field) }
      differences = [false, true].reject { run(left, _1) == run(right, _1) }
      return { status: :review, blank: differences } unless differences.empty?

      Constructor.verify(<<~LEAN, models: ReaderContracts::MODELS + %w[BehavioralDiff SharedReader])
        import SharedReader
        open BehavioralDiff
        def lhs : Expr := #{lean(left)}
        def rhs : Expr := #{lean(right)}
        def conditional := SharedReader.compare lhs rhs (by decide)
      LEAN
      { status: :conditional, review: "Check both reader identities, loaded cell, stable predicates and surrounding edits" }
    rescue Unknown => e
      { status: :unknown, review: e.message }
    end
  end
end
