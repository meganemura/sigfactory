# frozen_string_literal: true

require_relative "exits"

module Chain
  class Retain
    def initialize(old, current, reference)
      @old = old
      @current = current
      @reference = reference
    end

    def seeds(graph)
      Minimum.new(graph).bounds[:decisions].filter_map do |id|
        status, type = @reference[id]
        [id, type] if status == :typed && Graph.exact?(type)
      end.to_h
    end

    def compare(expected, table)
      expected.keys.map do |id|
        next :missing unless table.key?(id)
        type = table[id].type
        next :same if type == expected[id].type
        next :narrower if expected[id].type == "bool" && %w[true false].include?(type)
        :conflict
      end.tally
    end

    def measure
      prior = seeds(@old)
      expected = @old.close(prior)
      base = @current.close
      problem = Minimum.new(@current)
      required = prior.slice(*problem.forced)
      free = @current.close(required, base: base)
      optional = prior.except(*free.keys)
      raise "Search too large" if optional.size > 16
      chosen = nil
      tested = 0
      (0..optional.size).each do |n|
        chosen = optional.keys.combination(n).find do |ids|
          tested += 1
          table = @current.close(optional.slice(*ids), base: free)
          counts = compare(expected, table)
          !counts.key?(:missing) && !counts.key?(:conflict)
        end
        break if chosen
      end
      unassisted = @current.close(seeds(@current))
      summary = { prior: prior.size, required: required.size, optional: optional.size,
                  unassisted: compare(expected, unassisted), tested: tested }
      return summary.merge(feasible: false) unless chosen
      decisions = required.merge(optional.slice(*chosen))
      table = @current.close(decisions)
      raise "Inconsistent replay" unless table == @current.close(optional.slice(*chosen), base: free)
      retained_reasons = chosen.flat_map { |id| @current.barriers(id, free) }.tally
      partial = chosen.flat_map do |id|
        @current.rows.fetch(id).filter_map do |edge|
          value = edge.literal || table[edge.source]&.type
          next unless value
          next :consistent if value == decisions[id] || (decisions[id] == "bool" && %w[true false].include?(value))
          :review
        end
      end.tally
      checks = decisions.map do |id, type|
        answer = @current.answer(id, table)
        next :blocked unless answer
        next :circular if answer.decisions.include?(id)
        answer.type == type ? :same : :conflict
      end
      derived = table.except(*decisions.keys)
      yield decisions, derived if block_given?
      summary.merge(feasible: true, reasons: retained_reasons, partial: partial, kept: chosen.size, decisions: decisions.size,
                    checked: compare(expected, table), gained: (table.keys - expected.keys).size,
                    unconditional: base.values.count { _1.requires.empty? }, conditional: base.values.count { !_1.requires.empty? }, following: derived.size - base.size,
                    left: problem.inputs.size - table.size, checks: checks.tally,
                    reviews: derived.keys.sum { |id| @current.rows.fetch(id).flat_map(&:requires).uniq.size })
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p Chain::Retain.new(scan.graph, scan.exits, inventory(ARGV.last)).measure
end
