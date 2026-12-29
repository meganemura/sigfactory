# frozen_string_literal: true

require_relative "lineage"

module Chain
  class Supports < Lineage
    attr_reader :slots

    def self.load(root, project)
      scan = new.initialize_mode([:branch, :short_circuit])
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.index_files(root, project)
      modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.converge(modules)
      expanded = Insert.attach(scan.graph, scan.slots)
      missing = expanded.rows.keys.grep(/^v:/).select do |id|
        expanded.rows.fetch(id).all? { _1.stop == :no_visible_write }
      end
      stitched = Lineage.attach_writers(expanded, Lineage.group(expanded, modules, missing))
      [stitched, missing, scan.graph.rows.keys]
    end

    def self.minimal(sets)
      sets.uniq.sort_by(&:size).each_with_object([]) do |s, kept|
        kept << s unless kept.any? { _1.subset?(s) }
      end
    end

    # Every source is required. Distinct proofs of a source are alternatives.
    def self.solve(graph, choices)
      table = graph.rows.keys.to_h { |id| [id, choices.include?(id) ? [Set[id]] : []] }
      loop do
        changed = false
        graph.rows.each do |id, edges|
          next if edges.empty? || edges.any? { |e| e.message || !e.source }
          inputs = edges.map(&:source).uniq.map { table.fetch(_1, []) }
          next if inputs.any?(&:empty?)
          ways = inputs.reduce([Set.new]) { |a, b| minimal(a.product(b).map { |x, y| x | y }) }
          merged = minimal(table[id] + ways)
          changed ||= merged != table[id]
          table[id] = merged
        end
        break unless changed
      end
      table
    end
  end
end

module Chain
  class Frontier
    attr_reader :ways, :population

    def initialize
      @ways = {}
      @population = 0
    end

    def add(index, graph, missing, original, writers:)
      ids = original.reject { |id| id.start_with?("m:") && id.end_with?("#initialize") }
      @population += ids.size
      targets = ids - missing
      choices = writers ? targets.grep(/^v:/) : targets
      proofs = Supports.solve(graph, choices.to_set)
      targets.each do |id|
        paths = proofs.fetch(id).reject { _1.include?(id) }
        next if paths.empty?
        ways[[index, id]] = paths.map { |s| s.map { |x| [index, x] }.to_set }
      end
    end

    # Formal intents of the (minimal proof, decision) context.
    def closed
      intents = Set.new
      ways.values.flatten.uniq.each do |row|
        intents.merge(intents.map { _1 & row })
        intents << row
      end
      intents.reject(&:empty?).map do |intent|
        [intent, ways.count { |_, paths| paths.any? { intent.subset?(_1) } }, score(ways, intent)]
      end
    end

    def score(rows, seeds)
      rows.count { |id, paths| !seeds.include?(id) && paths.any? { _1.subset?(seeds) } }
    end

    def components
      candidates = ways.values.flatten.reduce(Set.new, :|)
      parts = []
      ways.each do |id, paths|
        scope = paths.reduce(Set.new, :|)
        scope << id if candidates.include?(id)
        linked, parts = parts.partition { |s| scope.intersect?(s) }
        parts << linked.reduce(scope, :|)
      end
      parts.map do |scope|
        [scope.to_a.sort, ways.select { |_, paths| paths.first.subset?(scope) }]
      end
    end

    def curves
      best = [[]]
      prior = [0]
      greedy = [0]
      blocks = components.map do |keys, rows|
        local = (0..keys.size).map do |k|
          keys.combination(k).max_by { score(rows, _1.to_set) }
        end
        values = local.map { score(rows, _1.to_set) }
        # Only retain the cheapest prefix up to the first local maximum.
        limit = values.index(values.max)
        totals = []
        best = (0..best.size - 1 + limit).map do |k|
          j = ([0, k - best.size + 1].max..[limit, k].min).max_by { prior[k - _1] + values[_1] }
          totals << prior[k - j] + values[j]
          best[k - j] + local[j]
        end
        prior = totals
        [keys, rows, Set.new]
      end
      loop do
        gain, key, selected = blocks.filter_map do |keys, rows, chosen|
          before = score(rows, chosen)
          (keys - chosen.to_a).map { |x| [score(rows, chosen | [x]) - before, x, chosen] }.max_by(&:first)
        end.max_by(&:first)
        break unless gain && gain.positive?
        selected << key
        greedy << greedy.last + gain
      end
      exact = best.map { score(ways, _1.to_set) }
      exact.each_index do |k|
        if k.positive? && exact[k] < exact[k - 1]
          exact[k] = exact[k - 1]
          best[k] = best[k - 1]
        end
      end
      [exact, greedy, best]
    end

    def report
      exact, greedy, picks = curves
      concepts = closed
      p population: population, reached: ways.size, alternatives: ways.values.map(&:size).tally,
        proofs: ways.values.flatten.map(&:size).tally, components: components.map { _1.first.size }.tally,
        closed: concepts.size, top: concepts.sort_by { |s, n, gain| [-n, -gain, s.size] }.first(5).map { |s,n,g| [s.size,n,g] }
      p first: picks.first(4).map { |set| set.map { _1.last[0] } }
      puts "budget,optimal,greedy"
      (0..[exact.size - 1, greedy.size - 1, population / 10].max).each do |k|
        puts [k, exact[k] || exact.last, greedy[k] || greedy.last].join(",")
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::Supports.load(*_1) }
  [true, false].each do |writers|
    frontier = Chain::Frontier.new
    runs.each_with_index { |args, i| frontier.add(i, *args, writers: writers) }
    frontier.report
  end
end
