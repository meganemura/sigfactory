# frozen_string_literal: true

require_relative "trade"
require_relative "demand"

module Chain
  class PathUses < Requirements
    EMPTY = [[Set.new.freeze, false].freeze].freeze
    LIMIT = 256

    def combine(left, right)
      found = Set.new
      left.each do |uses, done|
        if done
          found << [uses, true]
          next
        end
        right.each do |extra, stop|
          found << [uses | extra, stop]
          throw :skip, :large if found.size > LIMIT
        end
      end
      found.to_a
    end

    def paths(node)
      return EMPTY unless node
      return EMPTY if SCOPES.any? { node.is_a?(_1) }
      case node
      when Prism::IfNode, Prism::UnlessNode
        other = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
        combine(paths(node.predicate), paths(node.statements) | paths(other))
      when Prism::AndNode, Prism::OrNode
        combine(paths(node.left), EMPTY | paths(node.right))
      when Prism::CaseNode
        branches = paths(node.else_clause)
        node.conditions.reverse_each do |arm|
          checks = arm.conditions.reverse.reduce(branches) do |rest, condition|
            combine(paths(condition), paths(arm.statements) | rest)
          end
          branches = checks
        end
        combine(paths(node.predicate), branches)
      when Prism::ReturnNode
        paths(node.arguments).map { |uses, _| [uses, true] }
      when Prism::BeginNode, Prism::RescueModifierNode, Prism::WhileNode, Prism::UntilNode,
           Prism::ForNode, Prism::CaseMatchNode, Prism::BreakNode, Prism::NextNode,
           Prism::RedoNode, Prism::RetryNode, Prism::DefinedNode
        throw :skip, :unsupported
      else
        seq = node.compact_child_nodes.reduce(EMPTY) { |prior, child| combine(prior, paths(child)) }
        if node.is_a?(Prism::CallNode)
          throw :skip, :safe if node.safe_navigation?
          return combine(seq, [[Set[@sends.fetch(node)], false]]) if @sends.key?(node)
        end
        seq
      end
    end

    def classify(body, name)
      @sends = {}
      walk = lambda do |node|
        next unless node
        next if SCOPES.any? { node.is_a?(_1) }
        if node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::LocalVariableReadNode) &&
           node.receiver.depth.zero? && node.receiver.name == name
          shape = signature(node.receiver, node)
          @sends[node] = shape if shape.is_a?(Array)
        end
        node.compact_child_nodes.each { walk.call(_1) }
      end
      walk.call(body)
      return :none if @sends.empty?
      return :single if @sends.values.uniq.one?
      catch(:skip) do
        sets = paths(body).map(&:first).uniq
        common = sets.reduce(:&)
        @paths = sets
        @detail = [common.size, sets.any?(&:empty?), sets.any? { |xs| xs.size == @sends.values.uniq.size }]
        return :always_multi if common.size > 1
        return :sometimes_multi if sets.any? { _1.size > 1 }
        :separate
      end
    end

    def self.filter(sets, full, demand)
      apply = ->(xs) { xs.reduce(full) { |mask, (name, _)| mask & demand.mask(name.to_s) } }
      forced = apply.call(sets.reduce(:&))
      merged = apply.call(sets.reduce(:|))
      union = sets.map { apply.call(_1) }.reduce(:|)
      raise "Broken bounds" unless (union & merged) == merged && (forced & union) == union
      { reduced: union != full, overfiltered: merged != union, stronger: forced != union,
        empty: union.zero?, singleton: union.positive? && (union & (union - 1)).zero? }
    end

    def analyze(open, reference, puzzle, demand)
      filters = Hash.new { |h, k| h[k] = Hash.new(0) }
      rows = []
      defs.each do |key, bodies|
        next unless bodies.one?
        body = bodies.first
        parts = ResponseRoute.nodes(body)
        writes = parts.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        dynamic = parts.grep(Prism::CallNode).any? { REFLECTION.include?(_1.name) }
        body.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          @detail = @paths = nil
          status = dynamic || writes.include?(param.name) ? :unstable : classify(body.body, param.name)
          if open.include?(id) && %i[always_multi sometimes_multi separate].include?(status)
            result = PathUses.filter(@paths, puzzle.upper.fetch(id), demand)
            result.each { |k, v| filters[status][k] += 1 if v }
          end
          rows << [status, open.include?(id), reference.dig(id, 0), @detail]
        end
      end
      pending = rows.select { _1[1] }
      conditional = pending.select { _1.first == :sometimes_multi }
      { filters: filters, detail: conditional.map(&:last).tally, all: rows.map(&:first).tally, open: pending.map(&:first).tally,
        untyped: pending.select { _1[2] == :untyped }.map(&:first).tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Trade.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  ref = inventory(ARGV.last)
  graph = scan.model(scan.exits, ref)
  fixed, derived = scan.snapshot(graph, ref)
  open = Chain::Minimum.new(graph).inputs.keys.to_set - fixed.keys - derived.keys
  uses = Chain::PathUses.new
  uses.defs.merge!(scan.defs)
  puzzle = Chain::Puzzle.new(graph, extra: scan.defs.keys.map(&:first).uniq)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p uses.analyze(open, ref, puzzle, Chain::Demand.new(puzzle, {}, modules))
end
