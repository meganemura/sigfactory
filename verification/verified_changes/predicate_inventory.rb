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

    def check(root)
      counts = Hash.new(0)
      receivers = Hash.new(0)
      baseline = report(root) do |_code, defs|
        defs.each do |d|
          next if @proofs.key?(d.key)
          tail = d.node.body&.body&.last
          next unless tail.is_a?(Prism::CallNode) && SELECTORS.include?(tail.name)
          @current = d
          counts[tail.name] += 1
          receivers[target(tail.receiver) ? :indexed_summary : (tail.receiver&.type || :implicit)] += 1
        end
        []
      end
      candidate = MethodInputs.new(rules: BASE + [:integer]).report(root)
      types = candidate[:summaries].to_h { |s| [s[:key], s[:type]] }
      raise "lost or changed proof" unless baseline[:summaries].all? { types[_1[:key]] == _1[:type] }

      { app: File.basename(root), selectors: counts, receivers: receivers,
        before: baseline[:methods], after: candidate[:methods] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby predicate_inventory.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::PredicateInventory.new.check(_1) })
end
