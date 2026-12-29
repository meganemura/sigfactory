# frozen_string_literal: true

require_relative "tails"
require_relative "../transitions"

module Chain
  class Preserve < Tails
    IDENTITY = %i[tap each itself freeze].freeze
    attr_reader :events

    def build
      @events = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      if expr.is_a?(Prism::CallNode) && expr.receiver && IDENTITY.include?(expr.name) &&
         !expr.safe_navigation? && !expr.arguments
        escape = expr.block && (!expr.block.is_a?(Prism::BlockNode) ||
                 ResponseRoute.nodes(expr.block).any? { _1.is_a?(Prism::BreakNode) })
        status = if escape
                   :escape
                 elsif %i[each tap].include?(expr.name) != !!expr.block
                   :shape
                 else
                   :candidate
                 end
        @events << [target, expr.name, status]
        if status == :candidate && @enabled.include?(expr.name)
          return edge(target, kind, key, expr.receiver, requires + [:"returns_receiver_#{expr.name}", :ordinary_block_exit])
        end
      end
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root = ARGV.fetch(0)
  reference = inventory(ARGV.fetch(1))
  tree = Prism.parse(Input.read(root)).value
  base = nil
  groups = nil
  [[], [:tap], [:each], [:itself, :freeze], Chain::Preserve::IDENTITY].each do |mode|
    scan = Chain::Preserve.new.initialize_mode([:branch, :short_circuit] + mode)
    scan.scan(tree)
    graph = scan.build
    groups ||= scan.classify
    base ||= graph
    problem = Chain::Minimum.new(graph)
    delta = graph.close.keys - base.close.keys
    trial = Chain::Minimum.new(base)
    unlocked = trial.forced - problem.forced
    roots = unlocked.flat_map { problem.inputs.fetch(_1) }.uniq
    hits = roots.map { |id| (problem.close([id]) - problem.close([]) - [id]) & unlocked }.reduce(Set.new, :|)
    answers = Hash.new { |h, k| h[k] = Set.new }
    roots.each do |id|
      status, type = reference[id]
      next unless status == :typed && Chain::Graph.exact?(type)
      next if graph.close.key?(id)
      graph.close({id => type}).each do |target, answer|
        next unless target != id && unlocked.include?(target) && answer.decisions.include?(id)
        answers[target] << answer.type
      end
    end
    checks = answers.map do |target, types|
      status, type = reference[target]
      next :unchecked unless status == :typed && Chain::Graph.exact?(type)
      types == Set[type] ? :agree : :different
    end.tally
    p mode: mode, sites: scan.events.map { _1.drop(1) }.tally,
      touched: (scan.events.map(&:first) & groups.keys).size,
      forced: problem.forced.size, reached: Chain::Reach.new(graph).measure[:reachable],
      single_input: hits.size, typed: checks, gained: delta.size, following: (delta - scan.events.map(&:first)).size
  end
end
