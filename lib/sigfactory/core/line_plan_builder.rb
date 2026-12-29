# frozen_string_literal: true
# rbs_inline: enabled

require_relative "plan_builder"

module Sigfactory
  module Semantics
    # For an explicit comparison only. The assumed external step can
    # return any value. Its frame on existing types is a premise.
    class LinePlanBuilder < PlanBuilder
      # @rbs @ends: Array[[Integer, String, Integer]]
      # @rbs @names: Hash[Integer, String]

      #: (Hash[String, String]) -> void
      def initialize(texts)
        offset = 0
        @ends = texts.keys.sort.map do |path|
          start = offset
          offset += texts.fetch(path).count("\n") + 1
          [offset, path, start] #: [Integer, String, Integer]
        end
        @names = {}
      end

      def build_plan(program, hypotheses: [])
        @names.clear
        plan = super
        plan["hypotheses"] = plan.fetch("hypotheses") | @names.values
        plan
      end

      def expr_to_json(expr, canon = nil)
        if expr.is_a?(Havoc) || expr.is_a?(HavocAt)
          name = premise(expr.line, expr.reason)
          return super(Ext.new(hyps: [name], recv: nil, args: [], blk: nil), canon) if name
        end
        super
      end

      private

      #: (Integer, String) -> String?
      def premise(line, reason)
        return nil if line <= 0 || %w[parse_error unresolved_superclass unresolved_namespace unknown_writer_owner].include?(reason)

        file = @ends.bsearch { |last, _, _| last >= line }
        return nil unless file

        _, path, start = file
        @names[line] ||= "H_line_preserves_types:#{path}:#{line - start}"
      end
    end
  end
end
