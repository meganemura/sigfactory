# frozen_string_literal: true

# Conditional normal-result equations. Every source must agree. A decision
# supplies an entire slot, never just one path into a slot.
require "set"
require "json"

module Chain
  Edge = Data.define(:kind, :source, :literal, :stop, :requires, :message)
  Answer = Data.define(:type, :decisions, :requires, :depth) do
    def to_json(*)
      JSON.generate(type: type, decisions: decisions.to_a.sort, requires: requires.to_a.sort, depth: depth)
    end
  end

  class Graph
    attr_reader :rows

    def initialize
      @rows = {}
    end

    def add(target, kind, source: nil, literal: nil, stop: nil, requires: [], message: nil)
      @dependents = nil
      raise "One input per edge" unless [source, literal, stop].compact.one?
      (rows[target] ||= []) << Edge.new(kind, source, literal, stop, requires, message)
    end

    def self.exact?(type)
      type && type.match?(/\A(?:bool|true|false|nil|::[A-Z]\w*(?:::[A-Z]\w*)*)\z/) &&
        !%w[::Object ::BasicObject ::Array ::Hash ::Set ::Proc ::Class ::Module].include?(type)
    end

    def answer(key, table)
      edges = rows.fetch(key, [])
      return nil if edges.empty? || edges.any?(&:stop)
      sources = []
      types = edges.filter_map(&:literal)
      edges.each do |e|
        next unless e.source
        input = table[e.source]
        return unless input
        sources << input
        if e.message
          # A declared class is an upper bound. Dispatch to this exact
          # body requires an explicit separate assumption.
          input = table["m:#{input.type}##{e.message}"]
          return unless input
          sources << input
        end
        types << input.type
      end
      types.uniq!
      types = ["bool"] if types.size > 1 && (types - %w[true false bool]).empty?
      return unless types.one? && Graph.exact?(types.first)
      Answer.new(types.first, sources.flat_map { _1.decisions.to_a }.to_set,
                 (edges.flat_map(&:requires) + sources.flat_map { _1.requires.to_a }).to_set,
                 (sources.map(&:depth).max || -1) + 1)
    end

    def seed(key, type)
      raise "Invalid decision" unless rows.key?(key) && Graph.exact?(type)
      Answer.new(type, Set[key], Set.new, 0)
    end

    def dependents
      @dependents ||= rows.each_with_object(Hash.new { |h, k| h[k] = Set.new }) do |(k, es), index|
        es.each do |e|
          index[e.source] << k if e.source
          next unless e.message
          rows.each_key { |id| index[id] << k if id.start_with?("m:") && id.end_with?("##{e.message}") }
        end
      end
    end

    def close(decisions = {}, base: {})
      table = base.dup
      queue = base.empty? ? rows.keys : []
      decisions.each do |key, type|
        raise "Overlapping seeds" if table.key?(key)
        table[key] = seed(key, type)
        queue.concat(dependents[key].to_a)
      end
      queue.each do |key|
        next if table.key?(key)
        next unless (found = answer(key, table))
        table[key] = found
        queue.concat(dependents[key].to_a)
      end
      table
    end

    def barriers(key, table)
      reasons = rows.fetch(key).filter_map do |e|
        next :dispatch_target if e.message && table[e.source] && !table.key?("m:#{table[e.source].type}##{e.message}")
        e.stop || (e.source && !table.key?(e.source) ? :missing_input : nil)
      end
      return reasons.uniq unless reasons.empty?
      answer(key, table) ? [] : [:incompatible_inputs]
    end
  end
end
