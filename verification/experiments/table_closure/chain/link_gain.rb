# frozen_string_literal: true

require_relative "path_price"
require_relative "cohort_curve"

module Chain
  class LinkGain
    def self.classify(runs)
      result = Hash.new { |h, k| h[k] = Hash.new(0) }
      runs.each do |g, _|
        Minimum.new(g).forced.each do |id|
          kinds = g.rows.fetch(id).filter_map(&:stop).uniq
          result[kinds.one? ? kinds.first : :multiple][id[0]] += 1
        end
      end
      result
    end

    # Replace a stop only when every missing producer of that target
    # belongs to the trial class. Mentioning an input is not type evidence.
    def self.trial(graph, options, kind, grant)
      copy = Graph.new
      graph.rows.each do |id, edges|
        copy.rows[id] = edges
        next unless kind && edges.filter_map(&:stop).uniq == [kind]
        groups = options.fetch(id)
        raise "Missing observations" unless groups.size == edges.count(&:stop)
        next if !grant && groups.any?(&:empty?)
        copy.rows[id] = edges.reject(&:stop)
        if grant
          copy.add(id, :assumption, literal: :available)
        else
          groups.flat_map(&:keys).uniq.each { copy.add(id, :occurrence, source: _1) }
        end
      end
      copy
    end

    def self.measure(graphs)
      f = Placement.new
      models = graphs.each_with_index.map do |g, i|
        f.add(i, g, [], g.rows.keys, writers: false, literals: true)
        Minimum.new(g)
      end
      solver = Residual.new(f.ways)
      states = solver.ranges
      state = states[f.population / 10] || states.last
      inputs = solver.selected(state)
      base, followers = Set.new, Set.new
      models.each_with_index do |m, i|
        picked = inputs.filter_map { |j,id| id if i == j }
        free = m.close([])
        free.each { |id| base << [i,id] }
        (m.close(picked) - picked - free).each { |id| followers << [i,id] }
      end
      raise "Replay mismatch" unless base.size == f.baseline && followers.size == state.gain
      [base, followers]
    end

    def self.report(runs, projects)
      counts = classify(runs)
      ids = runs.each_with_index.flat_map { |(g,_),i| g.rows.keys.map { |id| [i,id] } }.to_set
      baseline = measure(runs.map(&:first))
      plans = counts.keys.reject { _1 == :multiple }.product([false,true]).to_h do |kind, grant|
        graphs = runs.map { |g, options| trial(g, options, kind, grant) }
        [[kind, grant], measure(graphs)]
      end
      masks = CohortCurve.masks(ids, projects)
      audit = ->(set) { CohortCurve.counts(set, masks) }
      p counts: counts, baseline: baseline.map(&audit)
      plans.each do |(kind, grant), (base, followers)|
        delta = ->(a,b) { audit.call(a).zip(audit.call(b)).map { |x,y| x-y } }
        p kind: kind, grant: grant, free: delta.call(base, baseline.first),
          gain: delta.call(followers, baseline.last), total: delta.call(base | followers, baseline.reduce(:|))
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::OccurrenceCut.collect(*_1) }
  Chain::LinkGain.report(runs, pairs.map(&:last))
end
