# frozen_string_literal: true

require "set"

module Chain
  # Each incidence can be covered by its call obligation or its body
  # obligation. An empty or incomplete lookup forces a direct check.
  class Cover
    def initialize(edges)
      @edges = edges
    end

    def augment(key, seen, match)
      @edges.fetch(key).any? do |body|
        next false unless seen.add?(body)
        next false if match.key?(body) && !augment(match.fetch(body), seen, match)
        match[body] = key
        true
      end
    end

    def solve
      forced, active = @edges.keys.partition { @edges.fetch(_1).empty? }
      match = {}
      active.each { augment(_1, Set.new, match) }
      left = (active - match.values).to_set
      queue = left.to_a
      right = Set.new
      queue.each do |key|
        @edges.fetch(key).each do |body|
          next unless right.add?(body)
          other = match.fetch(body)
          queue << other if left.add?(other)
        end
      end
      direct = @edges.keys.to_set - left
      raise "Uncovered" unless left.all? { |k| @edges.fetch(k).all? { right.include?(_1) } }
      raise "Bad matching" unless match.values.uniq.size == match.size &&
        match.all? { |body, key| @edges.fetch(key).include?(body) }
      raise "Gap" unless direct.size + right.size == match.size + forced.size
      { direct: direct, bodies: right, forced: forced, matching: match }
    end
  end
end
