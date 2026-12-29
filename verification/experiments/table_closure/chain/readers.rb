# frozen_string_literal: true

require_relative "lineage"

module Chain
  class Readers < Lineage
    def reads
      found = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        visit = lambda do |node|
          next unless node
          next if [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          found[field(key, node.name)] << key if node.is_a?(Prism::InstanceVariableReadNode)
          node.compact_child_nodes.each { visit.call(_1) }
        end
        visit.call(bodies.first.body)
      end
      found
    end

    def self.summarize(graph, modules, reads, reference)
      missing = reads.keys.reject { |id| graph.rows.fetch(id, []).any? { _1.stop != :no_visible_write } }
      groups = Lineage.group(graph, modules, missing)
      shared = groups.select { |_, fields| fields.size > 1 }
      aliases = shared.values.flatten
      distinct = {}
      shared.each do |writers, fields|
        fields.each do |id|
          name = id.split("@", 2).last
          reads.fetch(id).tally.each do |key, count|
            k = [key, name]
            distinct[k] ||= [count, Set.new, writers.include?("v:#{key.first}@#{name}")]
            distinct[k][1] << writers
            distinct[k][2] ||= writers.include?("v:#{key.first}@#{name}")
          end
        end
      end
      labels = shared.map do |writers, fields|
        refs = writers.map { reference[_1] }
        status = if refs.any? { !_1 || _1.first != :typed }
                   :unknown
                 elsif refs.map { _1[1] }.uniq.one?
                   :same
                 else
                   :different
                 end
        [status, fields.size]
      end
      { fields: reads.size, occurrences: reads.values.sum(&:size), missing: missing.size,
        located: groups.values.flatten.size, grouped: groups.values.map(&:size).tally,
        distinct: distinct.values.sum(&:first), same_owner: distinct.values.select(&:last).sum(&:first),
        multiple: distinct.values.select { _1[1].size > 1 }.sum(&:first),
        shared: aliases.size, new_fields: (aliases - graph.rows.keys).size,
        shared_reads: reads.slice(*aliases).values.sum(&:size),
        methods: reads.slice(*aliases).values.flatten(1).uniq.size,
        writers: shared.keys.flatten.uniq.size, labels: labels.tally }
    end

    def survey_reads(modules, reference)
      build
      found = reads
      result = Readers.summarize(graph, modules, found, reference)
      contextual = Hash.new { |h, k| h[k] = [] }
      descendants = Hash.new { |h, k| h[k] = [] }
      modules.each do |name, info|
        next unless info["class"] && name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        info.fetch("objects", []).each { descendants["::#{_1}"] << name }
      end
      found.each do |id, keys|
        name = id.split("@", 2).last
        keys.each do |key|
          descendants[key.first].each do |klass|
            kind, owner, info = FieldLookup.first(modules, [klass, false, key.last])
            next unless kind == :app && owner == key && info[2] == key.last
            contextual[field(["::#{klass}"], "@#{name}")] << key
          end
        end
      end
      { lexical: result, contextual: Readers.summarize(graph, modules, contextual, reference) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Readers.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.survey_reads(modules, inventory(ARGV.last))
end
