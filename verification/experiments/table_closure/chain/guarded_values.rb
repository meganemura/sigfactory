# frozen_string_literal: true

require_relative "reflected_dispatch"

module Chain
  module GuardedValues
    attr_reader :guard_sites

    def evaluate(node)
      return super unless @iterating
      if Prism::LocalVariableReadNode === node && @guarded_reads&.key?(node)
        return @guarded_reads.fetch(node).dup
      end
      return super unless Prism::AndNode === node || Prism::OrNode === node
      values = evaluate(node.left)
      throw :unknown if values.empty?
      values = (values - ["bool"]) | ["true","false"] if values.include?("bool")
      negative = Set["nil","false","::NilClass","::FalseClass"]
      # A module or broad superclass may include false/nil. Keep both
      # branches unless the value is a literal or a concrete class.
      uncertain = values.reject do |t|
        negative.include?(t) || t == "true" || t.start_with?("singleton(") ||
          (Graph.exact?(t) && @modules.dig(t.delete_prefix("::"),"class"))
      end
      yes = values - negative
      no = (values & negative) | uncertain
      short,forward = Prism::AndNode === node ? [no,yes] : [yes,no]
      return short if forward.empty?
      previous = @guarded_reads
      begin
        if Prism::LocalVariableReadNode === node.left && node.left.depth.zero?
          @guarded_reads = (previous || {}).dup
          ResponseRoute.nodes(node.right).grep(Prism::LocalVariableReadNode).each do |read|
            next unless read.depth.zero? && read.name == node.left.name
            @guarded_reads[read] = forward
          end
        end
        result = short | evaluate(node.right)
        (@guard_sites ||= Set.new) << node.location.start_offset
        result
      ensure
        @guarded_reads = previous
      end
    end
  end

  class GuardedArguments < NominalArguments
    include GuardedValues
  end

  class GuardedReaders < ReflectedDispatch
    include GuardedValues
  end
end
