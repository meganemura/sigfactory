# frozen_string_literal: true

require_relative "budget"

module Chain
  # A grant replaces every stopped edge of that kind by a free input.
  # It never creates a dependency or asserts a Ruby type.
  class Barriers
    attr_reader :local, :needs, :problem

    def initialize(graph)
      @graph = graph
      @problem = Minimum.new(graph)
      @local = problem.inputs.keys.to_h { |id| [id, graph.rows.fetch(id).filter_map(&:stop).to_set] }
      @needs = {}
      loop do
        before = needs.size
        problem.inputs.each do |id, deps|
          next if needs.key?(id) || !deps.all? { needs.key?(_1) }
          needs[id] = deps.reduce(local[id]) { |all, dep| all | needs.fetch(dep) }
        end
        break if needs.size == before
      end
    end

    def replay(grants)
      projected = Minimum.new(@graph)
      projected.forced.delete_if { |id| local[id].subset?(grants) }
      base = projected.close([])
      raise "Wrong support" unless base == needs.select { |_, s| s.subset?(grants) }.keys.to_set
      projected.bounds.except(:decisions, :cycles)
    end

    # Keep stopped rows with no fresh input as decisions. Supply grants
    # only on rows with fresh inputs. A row closed before any grant can never
    # be counted as following a decision.
    def dependency_ceiling
      projected = Minimum.new(@graph)
      base = problem.close([])
      projected.forced.delete_if { |id| projected.inputs.fetch(id).any? { !base.include?(_1) } }
      candidates = problem.inputs.keys.to_set - problem.close([]) - projected.forced
      # Each self-loop needs its own decision, even inside a larger SCC.
      loops = candidates.select { |id| projected.inputs.fetch(id).include?(id) }
      projected.forced.merge(loops)
      result = projected.bounds
      raise "Unresolved cycles" unless result[:lower] == result[:upper]
      raise "Unaccounted rows" unless result[:following] == candidates.size - loops.size - result[:cyclic_groups]
      result.except(:decisions, :cycles).merge(candidates: candidates.size, self_loops: loops.size)
    end

    def self.panel(graphs)
      cases = graphs.map { new(_1) }
      kinds = cases.flat_map { _1.local.values.flat_map(&:to_a) }.uniq.sort
      bits = kinds.each_with_index.to_h
      scores = Array.new(1 << kinds.size, 0)
      cases.each do |item|
        item.needs.each_value { |s| scores[s.sum { 1 << bits.fetch(_1) }] += 1 }
      end
      kinds.each_index do |i|
        scores.each_index { |m| scores[m] += scores[m ^ (1 << i)] if m[i] == 1 }
      end
      best = scores.each_index.group_by { _1.digits(2).sum }.sort.map do |_, masks|
        mask = masks.max_by { scores[_1] }
        [kinds.select { mask[bits[_1]] == 1 }, scores[mask]]
      end
      supports = cases.flat_map { _1.needs.values }.map { _1.to_a.sort }.tally
      singles = kinds.to_h { |k| [k, supports.fetch([k], 0)] }
      joint = supports.select { |s, _| s.size > 1 }
      { sizes: supports.group_by { |s, _| s.size }.transform_values { _1.sum(&:last) },
        singles: singles, joint: joint.sort_by { |_, n| -n }.take(8), best: best,
        ceiling: cases.map(&:dependency_ceiling),
        dependent: cases.sum { |c| c.problem.inputs.values.count { !_1.empty? } },
        receiver: cases.map { _1.replay(Set[:receiver]) }, all: cases.map { _1.replay(kinds.to_set) } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  graphs = ARGV.map do |root|
    scan = Chain::Source.new
    scan.scan(Prism.parse(Input.read(root)).value)
    Chain::Combination.trial(scan.defs, Chain::Combination::RULES)
  end
  Chain::Barriers.panel(graphs).each { |k, v| p [k, v] }
end
