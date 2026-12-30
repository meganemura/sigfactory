# frozen_string_literal: true

require_relative "entry_witnesses"
require_relative "truth_slice"

module Chain
  class IterationInputs < EntryWitnesses
    class Iteration < TruthSlice
      def self.read(block,body)
        return unless Prism::StatementsNode===block.body
        parts = ResponseRoute.nodes(block.body)
        return if parts.any? { |n| Prism::BlockNode===n || Prism::ReturnNode===n }
        return if parts.any? { |n| n.respond_to?(:depth) && n.depth.positive? && n.type.to_s.match?(/local_variable_.*(write|target)/) }
        analyze(body.copy(parameters:nil,body:block.body))
      end

      def initialize(body)
        @entry = body.body
        super
      end

      def flow(node,env)
        if node.equal?(@entry)
          names = ResponseRoute.nodes(node).grep(Prism::LocalVariableReadNode).map(&:name)
          env = names.to_h { |name| [name,Set[:unknown]] }
        end
        super
      end
    end

    def prepare_actuals(extra)
      super
      @iterations = {}.compare_by_identity
      @block_reads = {}.compare_by_identity
      @paths.each do |call,path|
        next if path.empty? || !call.arguments
        outer = path.last
        next unless Prism::CallNode===outer && Prism::BlockNode===outer.block
        ResponseRoute.nodes(call.arguments).grep(Prism::LocalVariableReadNode).each do |read|
          @block_reads[read] = outer.block if read.depth.zero?
        end
      end
    end

    def leaves(scope,expr)
      block = @block_reads[expr]
      return super unless block
      @trace << :iteration
      flow = @iterations[block] ||= Iteration.read(block,defs.fetch(scope).first)
      terms = flow&.values&.fetch(expr,nil)
      return super if !terms || terms.empty? || terms.include?(:unknown)
      # A verified lexical yield still needs a stable receiver for a send.
      # Do not reinterpret an operand in a potentially rebound context.
      witness = @bindings&.find do |site,bindings|
        @paths[site]&.last&.block.equal?(block) && site.arguments &&
          ResponseRoute.nodes(site.arguments).include?(expr) &&
          bindings.key?(@paths[site].last)
      end
      @trace << :assigned_origin
      throw :blocked,:block_context unless terms.all? do |term|
        next true if term==:nil || (Prism::Node===term && ProductCallers::TYPES.key?(term.type))
        next false unless witness && Prism::CallNode===term && !term.block
        @trace << :assigned_call
        !term.receiver || Prism::SelfNode===term.receiver ||
          Prism::ConstantReadNode===term.receiver || Prism::ConstantPathNode===term.receiver
      end
      @trace << :fresh_local
      @evidence << :iteration_write
      terms
    end
  end
end
