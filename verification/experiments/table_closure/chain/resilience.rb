# frozen_string_literal: true

require_relative "ordinary"

module Chain
  class Resilience < Ordinary
    def self.score(masks, chosen, size)
      rivals = ((1 << size) - 1) ^ chosen
      raise "No rival" if rivals.zero?
      layers = [rivals]
      masks.each do |mask|
        layers = (0..layers.size).map do |i|
          (layers.fetch(i, 0) & mask) | (i.zero? ? 0 : (layers[i - 1] & ~mask))
        end
      end
      distance = layers.index(&:positive?)
      raise "Not unique" if distance.zero?
      indices = masks.each_index.to_a
      pair = distance >= 2 && (1..(indices.size / 2)).any? do |n|
        indices.combination(n).any? do |left|
          masks.values_at(*left).reduce(:&) == chosen &&
            masks.values_at(*(indices - left)).reduce(:&) == chosen
        end
      end
      [distance, pair]
    end

    def measure(modules, reference)
      scores = {}
      audit(modules, reference) do |id, _, masks, chosen, size|
        scores[id] = Resilience.score(masks, chosen, size)
      end
      { distances: scores.values.map(&:first).tally, pairs: scores.values.count(&:last),
        robust: scores.select { |_, (d, _)| d >= 2 }.keys.map { reference.dig(_1, 0) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Resilience.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure(modules, inventory(ARGV.last))
end
