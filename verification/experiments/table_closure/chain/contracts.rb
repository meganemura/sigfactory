# frozen_string_literal: true

require_relative "family"
require_relative "minimum"

module Chain
  # Replace each missing family with an opaque contract node. Count
  # structural dependencies only. A shared key is not evidence of identity.
  class Contracts < Family
    attr_reader :contracts

    def initialize(granularity)
      super()
      @granularity = granularity
      @contracts = Hash.new { |h, k| h[k] = [] }
    end

    def edge(target, kind, key, expr, requires = [])
      count = sites.size
      result = super
      return result unless expr.is_a?(Prism::CallNode) && sites.size == count + 1 && sites.last[2].zero?
      last = graph.rows.fetch(target).last
      return result unless last.stop == :receiver
      signature = [expr.name, (expr.arguments&.arguments || []).map(&:type)]
      if @granularity == :origin
        origin_id = receiver_slot(expr.receiver, key)
        origin_id ||= [key.take(2), origin(expr.receiver, key)] if expr.receiver.is_a?(Prism::CallNode) && origin(expr.receiver, key)
        origin_id ||= [:site, expr.location.start_offset]
        signature << origin_id
      end
      id = contracts.key?(signature) ? contracts[signature].first.first : "contract-#{contracts.size}"
      contracts[signature] << [id, target]
      graph.rows.fetch(target).pop
      graph.add(id, :contract, stop: :outside) unless graph.rows.key?(id)
      graph.add(target, kind, source: id, requires: requires + [:contract_coverage])
    end

    def measure
      problem = Minimum.new(graph)
      base = problem.close([])
      ids = contracts.values.map { _1.first.first }
      each = ids.map { |id| (problem.close([id]) - base - [id]).size }
      together = (problem.close(ids) - base - ids).size
      needed = Set.new
      queue = (problem.close(ids) - base - ids).to_a
      seen = queue.to_set
      queue.each do |key|
        problem.inputs.fetch(key).each do |source|
          needed << source if ids.include?(source)
          queue << source if seen.add?(source)
        end
      end
      raise "Incomplete support" unless (problem.close(needed) - base - ids).size == together
      # The least closure excludes unsupported cycles. Reconstruct the
      # finite dependency tree of every reached target, sharing subtrees.
      support = base.to_h { |key| [key, Set.new] }
      ids.each { |id| support[id] = Set[id] }
      trace = lambda do |key|
        support[key] ||= problem.inputs.fetch(key).reduce(Set.new) { |s, dep| s | trace.call(dep) }
      end
      widths = (problem.close(ids) - base - ids).map { trace.call(_1).size }.tally
      raise "Missing support" if widths.key?(0)
      raise "Individual mismatch" unless widths.fetch(1, 0) == each.sum
      raise "Support mismatch" unless support.except(*ids).values.reduce(Set.new, :|) == needed
      { sites: contracts.values.sum(&:size), groups: ids.size, repeated: contracts.values.count { _1.size > 1 },
        maximum: contracts.values.map(&:size).max, individual: each.tally, together: together,
        required: needed.size, widths: widths, joint_only: together - each.sum }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "../input"
  ARGV.each do |root|
    tree = Prism.parse(Input.read(root)).value
    %i[shape origin].each do |mode|
      scan = Chain::Contracts.new(mode).initialize_mode([:branch, :short_circuit])
      scan.scan(tree)
      scan.build
      p mode => scan.measure
    end
  end
end
