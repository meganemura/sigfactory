# frozen_string_literal: true

require_relative "pool"

module Chain
  class StoreBudget < Pool
    def obligations(modules, reference, app)
      rows = []
      labels = {}
      audit_pool(modules) do |sets|
        sets.fetch(:lexical).each do |(id, key), (weight, cases, _)|
          next if cases.empty? || cases.any? { |_, state, writers| !state || writers.empty? }
          needed = cases.flat_map(&:last).uniq.map { [app, _1] }
          needed.each do |token|
            status, type = reference[token.last]
            next unless status == :typed
            atoms = type.split(" | ")
            next unless atoms.all? { Graph.exact?(_1) }
            labels[token] = (atoms | ["nil"]).sort
          end
          rows << [weight, needed, [app, id], [app, key]]
        end
      end
      [rows, labels]
    end

    def self.score(rows, chosen)
      present = rows.select { |_, writers, _, _| writers.all? { chosen.include?(_1) } }
      { reads: present.sum(&:first), fields: present.map { _1[2] }.uniq.size,
        methods: present.map(&:last).uniq.size }
    end

    def self.optimize(rows, labels)
      tokens = rows.flat_map { _1[1] }.uniq
      raise "Budget search too large" if tokens.size > 20
      frontier = (0..tokens.size).map do |budget|
        values = tokens.combination(budget).map { |chosen| score(rows, chosen.to_set)[:reads] }
        [values.max, values.count(values.max)]
      end
      restored = labels.keys.to_set
      optimal_pair = tokens.combination(2).max_by { score(rows, _1.to_set)[:reads] } || []
      pair_only = rows.select { |_, needs, _, _| needs.to_set == optimal_pair.to_set }.sum(&:first)
      pending = tokens - restored.to_a
      remaining = (0..pending.size).map do |n|
        pending.combination(n).map { score(rows, restored | _1)[:reads] }.max
      end
      comparable = rows.select { |_, needed, _, _| needed.all? { restored.include?(_1) } }
      { writers: tokens.size, frontier: frontier, restored: restored.size, covered: score(rows, restored),
        pair_only: pair_only, pair_known: optimal_pair.count { restored.include?(_1) }, remaining: remaining,
        conflicts: comparable.sum { |w, needs, _, _| labels.values_at(*needs).uniq.one? ? 0 : w },
        demand_size: rows.group_by { _1[1].size }.transform_values { _1.sum(&:first) } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  rows = []
  labels = {}
  ARGV.each_slice(2).with_index do |(root, project), app|
    scan = Chain::StoreBudget.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    demands, known = scan.obligations(modules, inventory(project), app)
    rows.concat(demands)
    labels.merge!(known)
  end
  p Chain::StoreBudget.optimize(rows, labels)
end
