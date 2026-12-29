# frozen_string_literal: true

require_relative "lineage"

module Chain
  module Discover
    module_function
    class Scanner < Lineage
      attr_reader :slots
    end

    # Each row is a conjunction. Stop at a visible field write and
    # treat that slot as a potential decision, even if it can be derived.
    def rank(graph, modules)
      fields = graph.rows.keys.grep(/^v:/)
      missing, writers = fields.partition { |id| graph.rows.fetch(id).all? { _1.stop == :no_visible_write } }
      inputs = writers.to_h { |id| [id, Set[id]] }
      missing.each do |id|
        parents = Lineage.writers(graph, modules, id)
        inputs[id] = parents.to_set unless parents.empty?
      end
      bridges = inputs.keys - writers
      loop do
        before = inputs.size
        graph.rows.each do |id, edges|
          next if inputs.key?(id) || edges.empty?
          next unless edges.all? { |e| !e.message && inputs.key?(e.source) }
          inputs[id] = edges.reduce(Set.new) { |s, e| s | inputs.fetch(e.source) }
        end
        break if inputs.size == before
      end
      # A writer may itself receive a pure transfer from other writers.
      groups = Hash.new { |h, set| h[set] = [] }
      graph.rows.each do |id, edges|
        next if bridges.include?(id) || edges.empty?
        next unless edges.all? { |e| !e.message && inputs.key?(e.source) }
        keys = edges.reduce(Set.new) { |s, e| s | inputs.fetch(e.source) }
        groups[keys] << id unless keys.include?(id)
      end
      groups.sort_by { |keys, targets| [-targets.size, keys.size] }
    end

    def replay(graph, modules, seeds)
      known = seeds.to_set.dup
      missing = graph.rows.keys.grep(/^v:/).select { |k| graph.rows[k].all? { _1.stop == :no_visible_write } }
      missing.each do |id|
        parents = Lineage.writers(graph, modules, id)
        known << id if !parents.empty? && parents.all? { seeds.include?(_1) }
      end
      loop do
        before = known.size
        graph.rows.each do |id, edges|
          next if edges.empty? || known.include?(id)
          known << id if edges.all? { |e| !e.message && known.include?(e.source) }
        end
        break if known.size == before
      end
      known - seeds - missing
    end

    def scan(root, project)
      s = Scanner.new.initialize_mode([:branch, :short_circuit])
      s.scan(Prism.parse(Input.read(root)).value)
      s.index_files(root, project)
      modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
      s.converge(modules)
      graph = Insert.attach(s.graph, s.slots)
      rank(graph, modules).map do |keys, targets|
        reached = replay(graph, modules, keys)
        raise "Unsupported target" unless targets.all? { reached.include?(_1) }
        lost = keys.map { |key| (targets - replay(graph, modules, keys - [key]).to_a).size }
        yield keys, targets if block_given?
        { inputs: keys.size, targets: targets.size, kinds: targets.map { _1[0] }.tally, lost: lost.sort }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    rows = Chain::Discover.scan(root, project)
    p groups: rows.size, best: rows.first, distribution: rows.map { _1[:targets] }.tally
  end
end
