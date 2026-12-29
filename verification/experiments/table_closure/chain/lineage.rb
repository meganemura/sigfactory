# frozen_string_literal: true

require_relative "insert"

module Chain
  class Lineage < Insert
    def self.writers(graph, modules, field)
      owner, name = field.delete_prefix("v:::").split("@", 2)
      chain = modules.dig(owner, "objects")
      return [] unless name && chain&.include?(owner)
      chain.uniq.filter_map do |ancestor|
        key = "v:::#{ancestor}@#{name}"
        key if graph.rows.fetch(key, []).any? { _1.stop != :no_visible_write }
      end.sort
    end

    def self.group(graph, modules, fields)
      fields.group_by { writers(graph, modules, _1) }.reject { |k, _| k.empty? }
    end

    def self.attach_writers(expanded, groups)
      copy = Graph.new
      copy.rows.merge!(expanded.rows.transform_values(&:dup))
      groups.each do |writers, fields|
        raise "Missing writer" if writers.empty? || writers.any? { !copy.rows.key?(_1) }
        fields.each do |field|
          inputs = copy.rows.fetch(field)
          raise "Local store" unless inputs.all? { _1.stop == :no_visible_write }
          inputs.clear
          writers.each do |writer|
            copy.add(field, :write, source: writer, requires: %i[all_stores receiver_ancestry field_identity initialized])
          end
        end
      end
      copy
    end

    def self.trace(expanded, groups, reference)
      stitched = attach_writers(expanded, groups)
      groups.filter_map do |writers, fields|
        next unless fields.size > 1
        seeds = writers.to_h { [_1, "::Shop"] }
        previous = expanded.close(seeds)
        active = stitched.close(seeds)
        extra = active.keys - previous.keys - fields
        raise "Unexpected dependency" unless extra.all? { active[_1].decisions == writers.to_set }
        # Only identity paths can transport a whole optional contract unchanged.
        carried = writers.to_set
        (extra + fields).sort_by { active.fetch(_1).depth }.each do |target|
          edges = stitched.rows.fetch(target)
          next unless edges.all? { |e| !e.message && carried.include?(e.source) }
          carried << target
        end
        labels = writers.map { |id| reference[id] }
        optional = labels.all? { |r| r && r.first == :typed && r[1].end_with?(" | nil") } &&
                   labels.map { _1[1] }.uniq.one?
        lost = writers.map do |id|
          reduced = stitched.close(seeds.except(id))
          (extra - reduced.keys).size
        end
        { optional: optional, carriers: extra.count { carried.include?(_1) },
          status: extra.map { reference.dig(_1, 0) }.tally, inputs: writers.size, aliases: fields.size, extra: extra.size, lost: lost,
          parameters: extra.count { _1.start_with?("p:") }, depth: extra.map { active[_1].depth }.tally }
      end
    end

    def self.profile(graph, modules, slots, reference = {})
      expanded = Insert.attach(graph, slots)
      fields = slots.map { _1[1] }.uniq
      all = expanded.rows.keys.select { _1.start_with?("v:") }
      unwritten = all.select { |id| expanded.rows.fetch(id).all? { _1.stop == :no_visible_write } }
      groups = group(graph, modules, unwritten)
      inputs = group(graph, modules, fields & unwritten)
      counts = {}
      [[:separate, false], [:shared, true]].each do |mode, shared|
        seeds = {}
        inputs.each_with_index do |(_, ids), i|
          ids.each { |id| seeds[id] = "::Shop#{shared ? i : seeds.size}" }
        end
        base = graph.close(seeds.slice(*graph.rows.keys))
        answers = expanded.close(seeds).except(*base.keys, *seeds.keys)
        targets = slots.map(&:first).uniq
        counts[mode] = { inputs: seeds.size, labels: seeds.values.uniq.size,
                         direct: (answers.keys & targets).size, following: (answers.keys - targets).size }
      end
      { missing: unwritten.size, ancestors: groups.values.flatten.size, sizes: groups.values.map(&:size).tally,
        inputs: (fields & unwritten).size, shared_sources: inputs.map { |k, v| [k.size, v.size] }.tally,
        counts: counts, trace: trace(expanded, groups, reference),
        prior: trace(graph, group(graph, modules, unwritten & graph.rows.keys), reference) }
    end

    def survey(modules, reference)
      converge(modules)
      Lineage.profile(graph, modules, @slots, reference)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Lineage.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.index_files(ARGV.first, ARGV.last)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.survey(modules, inventory(ARGV.last))
end
