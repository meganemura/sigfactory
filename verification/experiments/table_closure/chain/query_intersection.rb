# frozen_string_literal: true

require_relative "query_setter"

module Chain
  class QueryIntersection < QuerySetter
    # Minimum number of extra message names reproducing the full intersection.
    def self.solve(domain, constraints)
      initial = domain.keys.to_set
      costs = { initial => 0 }
      constraints.each do |allowed|
        costs.to_a.each do |set, cost|
          reduced = set & allowed
          costs[reduced] = [costs.fetch(reduced, cost + 1), cost + 1].min
        end
      end
      result = costs.keys.min_by(&:size)
      [domain.slice(*result), costs.fetch(result),
       constraints.count { |allowed| (initial & allowed) == result && result != initial }]
    end

    def intersections(tree, modules)
      lookup = Relation.new(modules)
      measure_setters(tree, modules) do |sites, domains|
        records = sites.keys.zip(domains).map do |id, domain|
          extra = demands[id] - sites.fetch(id).map { _1.first.to_s }
          constraints = extra.map do |name|
            domain.keys.select { |k| lookup.lookup(modules.dig(k, "objects"), name) }.to_set
          end
          result, cost, singles = QueryIntersection.solve(domain, constraints)
          [result, [extra.size, cost, singles]]
        end
        return { messages: records.sum { _1.last.first }, minima: records.map { _1.last[1] }.tally, singletons: records.sum { _1.last.last }, remaining: QuerySetter.counts(records.map(&:first)) }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QueryIntersection.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.intersections(tree, modules)
end
