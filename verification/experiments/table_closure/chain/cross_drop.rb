# frozen_string_literal: true

require_relative "ordinary"

module Chain
  class CrossDrop < Ordinary
    def self.stable?(groups, masks, chosen, full)
      groups.each_index.all? do |i|
        retained = groups.each_index.reject { _1 == i }.flat_map { groups[_1].to_a }.uniq
        masks.keys.all? do |name|
          (retained - [name]).reduce(full) { |m, key| m & masks.fetch(key) } == chosen
        end
      end
    end

    def measure(modules, reference)
      classes = modules.keys.select { modules[_1]["class"] }
      retained = {}
      counts = Hash.new(0)
      audit(modules, reference) do |id, names, masks, chosen, size|
        next unless CrossDrop.stable?(@contexts.fetch(id).values, names.zip(masks).to_h, chosen, (1 << size) - 1)

        counts[:stable] += 1
        counts[reference.dig(id, 0) || :absent] += 1
        type = "::#{classes.fetch(chosen.bit_length - 1)}"
        if graph.rows.key?(id) && Graph.exact?(type) && type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
          retained[id] = type
        end
      end
      seeds = retained.except(*graph.close.keys)
      counts[:optional_labels] = seeds.count do |id, type|
        status, label = reference[id]
        status == :typed && label.split(" | ").sort == [type, "nil"].sort
      end
      all = graph.close(seeds)
      yield seeds, all if block_given?
      counts[:destinations] = all.except(*graph.close.keys, *seeds.keys).keys.map { reference.dig(_1, 0) }.tally
      children = seeds.keys.flat_map { graph.dependents[_1].to_a }.uniq
      counts[:no_exit] = seeds.keys.count { graph.dependents[_1].empty? }
      counts[:barriers] = (children - all.keys).flat_map { graph.barriers(_1, all) }.tally
      replay(seeds, reference, counts)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::CrossDrop.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure(modules, inventory(ARGV.last))
end
