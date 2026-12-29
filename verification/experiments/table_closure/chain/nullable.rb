# frozen_string_literal: true

require_relative "cross_drop"

module Chain
  class Nullable < CrossDrop
    def self.worlds(graph, seeds, all)
      targets = all.keys - graph.close.keys - seeds.keys
      raise "Dispatch requires separate transfer" if targets.any? { |id| graph.rows.fetch(id).any?(&:message) }
      witnesses = {}
      (0..seeds.size).each do |n|
        seeds.keys.combination(n) do |subset|
          possible = subset.to_set
          queue = subset.dup
          queue.each do |id|
            graph.dependents[id].each do |child|
              next if seeds.key?(child) || !all.key?(child)
              queue << child if possible.add?(child)
            end
          end
          affected = targets.select { possible.include?(_1) }
          expected = targets.select { |id| all[id].decisions.intersect?(subset.to_set) }
          raise "Support mismatch" unless expected == affected
          witnesses[subset] = affected
        end
      end
      needed = witnesses.select { |_, affected| affected.empty? }.keys.max_by(&:size)
      { worlds: witnesses.size, distinct: witnesses.values.uniq.size,
        changes: witnesses.values.map(&:size).tally, checks: seeds.size - needed.size,
        baseline: targets.size, invariant: (targets - witnesses.values.flatten).size }
    end

    def audit_nil(modules, reference)
      result = nil
      measure(modules, reference) do |seeds, all|
        result = Nullable.worlds(graph, seeds, all)
        nil_chain = modules.fetch("NilClass").fetch("objects")
        result[:nil_missing_send] = (all.keys - graph.close.keys - seeds.keys).count do |id|
          @contexts.fetch(id, {}).values.any? do |names|
            names.any? { |name| nil_chain.none? { modules.dig(_1, "methods", name) } }
          end
        end
      end
      result
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Nullable.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.audit_nil(modules, inventory(ARGV.last))
end
