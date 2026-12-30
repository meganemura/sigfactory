# frozen_string_literal: true

require_relative "collection_results"
require_relative "assignment_results"
require_relative "branch_results"
require_relative "index_results"
require_relative "factory_results"

module Chain
  # One evaluator, one frame stack and one evidence ledger. A proof
  # cannot transfer a positive result from a different invocation.
  class CombinedResults < CollectionResults
    include AssignmentResults::Transfer
    include BranchResults::Transfer
    include IndexResults::Transfer
    include KeywordResults::Transfer
    include FactoryResults::Transfer

    KINDS = %i[assignment_value branch_fact index_projection keyword_binding
               factory_binding fresh_collection block_exit].freeze
    attr_accessor :cohort
    attr_reader :evidence

    def eligible?(id)
      return false unless cohort.include?(id)
      @current = id
      @screening = false
      @events ||= {}
      @events[id] = []
      @evidence ||= {}
      true
    end

    def required_evidence = :fixed_definitions

    # A method with a collection name may be an ordinary application
    # method. Discard the failed specialization's proof before checking
    # dispatch. Never retry a block whose effects we could not bound.
    def send_result(node,ctx)
      return super unless !node.block && node.receiver && !node.attribute_write? &&
        (IndexResults.read?(node) || BUILDERS.include?(node.name))
      snapshot = [@needs.dup,@sources.dup,@used.dup,@built.dup]
      attempt = catch(:stop) { super }
      return attempt if Array===attempt
      @needs,@sources,@used,@built = snapshot
      throw :stop,attempt if attempt==:limit || attempt==:recursion
      events[@current] << :retry_dispatch
      result = BlockResults.instance_method(:send_result).bind_call(self,node,ctx)
      events[@current] << :ordinary_result
      result
    end

    def proof(id)
      @needs = Set.new
      result = super
      throw :stop,:single_rule if (@needs.to_a & KINDS).size<2
      @needs << :composed
      result
    ensure
      @evidence[id] = @needs.to_a & KINDS
    end

    # Assignment transfer can return the RHS without going through
    # the collection pass. Keep its alias veto at the outer boundary.
    def value(node,ctx)
      result = super
      if node && node.type.to_s.include?("write") && result.any? { |term| @built.include?(term) }
        throw :stop,:stored_collection
      end
      result
    end
  end
end
