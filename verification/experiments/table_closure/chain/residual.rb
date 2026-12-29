# frozen_string_literal: true

require_relative "occurrence_cut"

module Chain
  class Residual < ReceiverCeiling
    # Drop impossible proofs before decomposing each residual problem.
    # At-most budgets allow omitting decisions that can no longer help.
    def reduce_rows(rows, key, take)
      rows.each_with_object({}) do |(id, paths), out|
        next if take && id == key
        rest = if take
                 Supports.minimal(paths.map { |s| s.include?(key) ? s - [key] : s })
               else
                 paths.reject { _1.include?(key) }
               end
        out[id] = rest unless rest.empty?
      end
    end

    def charged?(_key) = true

    def solve(keys, rows, chosen = Set.new)
      return super if keys.size <= 6 && keys.all? { charged?(_1) }
      free = keys.to_set
      groups = []
      freq = Hash.new(0)
      rows.each do |id, paths|
        scope = paths.reduce(Set.new, :|)
        scope << id if free.include?(id)
        scope.each { freq[_1] += 1 }
        linked, groups = groups.partition { |s, _| scope.empty? ? s.empty? : s.intersect?(scope) }
        members = [id]
        linked.each { |s, ids| scope.merge(s); members.concat(ids) }
        groups << [scope, members]
      end
      return [leaf(rows, {}, chosen)] if freq.empty?
      if groups.size > 1
        return groups.map { |s, ids| solve(s.to_a, rows.slice(*ids), chosen) }.reduce { |a,b| product(a,b) }
      end
      key = freq.max_by(&:last).first
      rest = freq.keys - [key]
      no = solve(rest, reduce_rows(rows, key, false), chosen)
      yes = solve(rest, reduce_rows(rows, key, true), chosen | [key])
      unless charged?(key)
        return Array.new([no.size, yes.size].max) do |k|
          x, y = no[k], yes[k]
          x && y ? x.tie(y) : x || y
        end
      end
      [no.first] + (1..[no.size - 1, yes.size].max).map do |k|
        x = no[k]
        y = yes[k - 1]
        x && y ? x.tie(y) : x || y
      end
    end
  end
end

module Chain
  class Residual
    def self.report(runs, roles: nil)
      f = Placement.new
      models = runs.each_with_index.map do |(g, options), i|
        graph = OccurrenceCut.relaxation(g, options, roles)
        f.add(i, graph, [], graph.rows.keys, writers: false, literals: true)
        Minimum.new(graph)
      end
      base = models.map { _1.close([]) }
      solver = new(f.ways)
      states = solver.ranges
      greedy = Chain::Prefix.new
      greedy.ways.merge!(f.ways)
      order = greedy.order(1)
      last = states.index(states.last)
      p baseline: f.baseline, individual: f.ways.size, saturation: last, max: states.last.gain
      states.take(last + 1).each_with_index do |state, k|
        selected = solver.selected(state)
        realized = models.each_with_index.flat_map do |model, i|
          seeds = selected.filter_map { |j, id| id if i == j }
          (model.close(seeds) - seeds - base[i]).map { |id| [i, id] }
        end.to_set
        expected = f.ways.filter_map do |id, sets|
          id if !selected.include?(id) && sets.any? { _1.subset?(selected) }
        end.to_set
        raise "Bad witness" unless selected.size <= k && realized.size == state.gain && realized == expected
        next unless [1, 2, 10, 42, 100, 247, 393, last].include?(k)
        p budget: k, optimal: state.gain, greedy: f.score(f.ways, order.take(k).to_set),
          kinds: selected.map { _1.last[0] }.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  roles = ARGV.first == "--stages" ? [[], [:root], [:root, :receiver], [:root, :receiver, :argument], nil] : [nil]
  ARGV.shift if roles.size > 1
  runs = ARGV.each_slice(2).map { Chain::OccurrenceCut.collect(*_1) }
  roles.each do |set|
    p roles: set
    Chain::Residual.report(runs, roles: set)
  end
end
