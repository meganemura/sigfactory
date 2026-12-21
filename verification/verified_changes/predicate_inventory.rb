# frozen_string_literal: true

require_relative "assignment_coverage"

module VerifiedChanges
  # A receiver summary is a prerequisite here, never a dispatch witness.
  class PredicateInventory < MethodInputs
    BASE = (AssignmentCoverage::BASE + %i[setter ivar]).freeze
    SELECTORS = %i[! present? blank? nil? ==].freeze

    def initialize
      super(rules: BASE)
    end

    # An indexed definition is only a candidate. Inheritance, inclusion,
    # generated accessors and runtime changes require separate evidence.
    def receiver_gap(call)
      owner, singleton = @current.key
      case call.receiver
      when nil, Prism::SelfNode
        # Keep the caller's lexical owner and dispatch side.
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        owner = call.receiver.slice.delete_prefix("::")
        singleton = true
      else
        return :dynamic_receiver
      end
      entries = @index.fetch([owner, singleton, call.name], [])
      return :missing_definition if entries.empty?
      return :ambiguous_definition unless entries.one?

      :indexed_candidate
    end

    def check(root)
      counts = Hash.new(0)
      receivers = Hash.new(0)
      gaps = Hash.new(0)
      baseline = report(root) do |_code, defs|
        defs.each do |d|
          next if @proofs.key?(d.key)
          tail = d.node.body&.body&.last
          next unless tail.is_a?(Prism::CallNode) && SELECTORS.include?(tail.name)
          @current = d
          counts[tail.name] += 1
          gaps[receiver_gap(tail.receiver)] += 1 if tail.receiver.is_a?(Prism::CallNode)
          receivers[target(tail.receiver) ? :indexed_summary : (tail.receiver&.type || :implicit)] += 1
        end
        []
      end
      candidate = MethodInputs.new(rules: BASE + [:integer]).report(root)
      types = candidate[:summaries].to_h { |s| [s[:key], s[:type]] }
      raise "lost or changed proof" unless baseline[:summaries].all? { types[_1[:key]] == _1[:type] }

      { app: File.basename(root), selectors: counts, receivers: receivers, inner_calls: gaps,
        before: baseline[:methods], after: candidate[:methods] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby predicate_inventory.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::PredicateInventory.new.check(_1) })
end
