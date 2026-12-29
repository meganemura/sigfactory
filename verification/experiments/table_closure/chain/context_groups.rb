# frozen_string_literal: true

require_relative "resilience"

module Chain
  class ContextGroups < Ordinary
    def measure(modules, reference)
      counts = Hash.new(0)
      audit(modules, reference) do |id, names, masks, chosen, size|
        lookup = names.zip(masks).to_h
        callers = @contexts.fetch(id).values.map { |group| group.map { lookup.fetch(_1) }.reduce(:&) }
        by_name = Resilience.score(masks, chosen, size).first > 1
        distance, pair = Resilience.score(callers, chosen, size)
        counts[[by_name, distance > 1]] += 1
        counts[:multiple] += 1 if callers.size > 1
        counts[:pair] += 1 if pair
        counts[:direct_pair] += 1 if callers.count(chosen) >= 2
        counts[reference.dig(id, 0) || :absent] += 1 if distance > 1
      end
      counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::ContextGroups.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure(modules, inventory(ARGV.last))
end
