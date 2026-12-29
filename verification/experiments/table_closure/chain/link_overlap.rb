# frozen_string_literal: true

require_relative "link_gain"

module Chain
  class LinkOverlap < LinkGain
    def self.differences(before, after)
      previous = before.reduce(:|)
      current = after.reduce(:|)
      { added: current - previous, lost: previous - current,
        promoted: before.last & after.first, new_followers: after.last - previous }
    end

    def self.report(runs, projects)
      ids = runs.each_with_index.flat_map { |(g,_),i| g.rows.keys.map { |id| [i,id] } }.to_set
      counts = classify(runs)
      previous = measure(runs.map(&:first))
      trials = counts.keys.reject { _1 == :multiple }.to_h do |kind|
        graphs = runs.map { |g, o| trial(g, o, kind, false) }
        [kind, measure(graphs)]
      end
      all = measure(runs.map { |g,o| OccurrenceCut.relaxation(g,o,nil) })
      single = trials.values.map { |pair| differences(previous, pair)[:added] }
      masks = CohortCurve.masks(ids, projects)
      view = ->(set) { CohortCurve.counts(set, masks) }
      union = single.reduce(:|)
      joint = differences(previous, all)
      p population: view.call(ids), previous: previous.map(&view), together: all.map(&view)
      p sum: single.map(&view).transpose.map(&:sum), union: view.call(union),
        only_joint: view.call(joint[:added] - union), displaced: view.call(union - joint[:added])
      trials.merge(together: all).each do |kind, pair|
        p kind: kind, **differences(previous, pair).transform_values(&view)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::OccurrenceCut.collect(*_1) }
  Chain::LinkOverlap.report(runs, pairs.map(&:last))
end
