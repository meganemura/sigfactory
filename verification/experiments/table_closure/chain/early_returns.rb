# frozen_string_literal: true

require_relative "guarded_values"

module Chain
  module EarlyReturns
    attr_reader :early_sites

    def exits(d,key,rbs = nil)
      prior = @after_return
      @after_return = {}
      if @iterating && Prism::StatementsNode === d.body
        guarded = Set.new
        d.body.body.each do |stmt|
          unless guarded.empty?
            ResponseRoute.nodes(stmt).grep(Prism::LocalVariableReadNode).each do |read|
              @after_return[read] = true if read.depth.zero? && guarded.include?(read.name)
            end
          end
          next unless Prism::UnlessNode === stmt && !stmt.else_clause
          pred = stmt.predicate
          next unless Prism::LocalVariableReadNode === pred && pred.depth.zero?
          next unless Prism::ReturnNode === stmt.statements&.body&.last
          # Only parameters without writes or a single dominating assignment.
          writes = ResponseRoute.nodes(d).select do |n|
            n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name == pred.name
          end
          next unless writes.empty? || (writes.one? && Prism::LocalVariableWriteNode === writes.first &&
            d.body.body.include?(writes.first) && writes.first.location.end_offset <= pred.location.start_offset)
          guarded << pred.name
        end
      end
      super
    ensure
      @after_return = prior
    end

    def evaluate(node)
      values = super
      return values unless @after_return&.key?(node)
      narrowed = values - %w[nil ::NilClass false ::FalseClass bool]
      narrowed << "true" if values.include?("bool")
      throw :unknown if narrowed.empty?
      (@early_sites ||= Set.new) << node.location.start_offset if narrowed != values
      narrowed
    end
  end

  class EarlyArguments < GuardedArguments
    include EarlyReturns
  end

  class EarlyReaders < GuardedReaders
    include EarlyReturns
  end
end
