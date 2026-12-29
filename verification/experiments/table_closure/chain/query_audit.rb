# frozen_string_literal: true

require_relative "query_intersection"

module Chain
  class QueryAudit < QueryIntersection
    def self.compare(names, label)
      return :empty if names.empty?
      return :many if names.size > 1
      status, type = label
      return status || :absent unless status == :typed
      atoms = type.split(" | ") - ["nil"]
      base = "::#{names.first}"
      return :state if atoms.include?("#{base} & #{base}::_Unsaved") &&
                       (atoms - [base, "#{base} & #{base}::_Unsaved"]).empty?
      return :complex unless atoms.one? && Graph.exact?(atoms.first)
      atoms.first == "::#{names.first}" ? :same : :different
    end

    def audit_fields(modules, reference)
      build
      fields = (graph.rows.keys | demands.keys | reads.keys).grep(/^v:/)
      models = modules.filter_map { |k, v| k if v["class"] && v["objects"]&.include?("ActiveRecord::Base") }.to_set
      index = Hash.new { |h, k| h[k] = Set.new }
      modules.each do |klass, info|
        next unless info["class"] && klass.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        info.fetch("objects", []).each do |ancestor|
          methods = modules.dig(ancestor, "methods")
          break unless methods
          methods.each_key { |name| index[name] << klass }
        end
      end
      fields.map do |id|
        next :no_demand if demands[id].empty?
        all = demands[id].map { index[_1] }.reduce(:&)
        ar = all & models
        kind = QueryAudit.compare(ar, reference[id])
        yield id, ar, all, kind if block_given?
        [kind, all.size == 1 ? :unique : all.empty? ? :empty : :many]
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  total = Hash.new(0)
  ARGV.each_slice(2) do |root, project|
    scan = Chain::QueryAudit.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    scan.audit_fields(modules, inventory(project)).each { |key, n| total[key] += n }
  end
  p total
end
