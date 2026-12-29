# frozen_string_literal: true

require_relative "query_audit"

module Chain
  class QueryCross < QueryAudit
    def self.compare_sources(expected, writers, labels)
      return :no_writer if writers.empty?
      tags = writers.filter_map { labels.dig(_1, 1) }
      return :unresolved if tags.empty?
      return :conflict if tags.any? { _1 != "::#{expected} | nil" }
      tags.size == writers.size ? :covered : :partial
    end

    def cross(modules, reference)
      targets = {}
      audit_fields(modules, reference) do |id, ar, all, kind|
        targets[id] = ar.first if all.one? && %i[absent untyped].include?(kind)
      end
      labels = origins(modules, graph.rows.keys.grep(/^v:/))
      groups = Set.new
      barriers = Hash.new(0)
      counts = targets.map do |id, expected|
        writers = Lineage.writers(graph, modules, id)
        state = QueryCross.compare_sources(expected, writers, labels)
        yield id, writers, state if block_given?
        groups << writers if state == :covered
        missing = writers.reject { labels.key?(_1) }
        reasons = missing.flat_map do |k|
          graph.rows.fetch(k).map do |edge|
            edge.stop || { "p" => :parameter, "m" => :result, "v" => :field }.fetch(edge.source&.slice(0), :literal)
          end
        end.uniq
        barriers[reasons.one? ? reasons.first : :mixed] += 1 unless missing.empty?
        state
      end.tally
      { counts: counts, covered_groups: groups.size, barriers: barriers }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  total = { counts: Hash.new(0), covered_groups: 0, barriers: Hash.new(0) }
  ARGV.each_slice(2) do |root, project|
    scan = Chain::QueryCross.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    result = scan.cross(modules, inventory(project))
    total[:covered_groups] += result[:covered_groups]
    %i[counts barriers].each { |k| result[k].each { |key, n| total[k][key] += n } }
  end
  p total
end
