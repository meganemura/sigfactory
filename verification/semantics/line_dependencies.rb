# frozen_string_literal: true

require_relative "line_change"

# A conditional match with two shared premises is not two separate gains.
# Re-run both possible orders, including the common start and end only once.
module LineDependencies
  extend self

  def experiment
    first = LineChange::SOURCE.sub("mystery", "mystery\n    other_call")
    reports = [false, true].product([false, true]).to_h do |a, b|
      source = first.sub("mystery", a ? "nil" : "mystery").sub("other_call", b ? "nil" : "other_call")
      rows = Dir.mktmpdir { |dir| LineChange.run(dir, source) }
      expected = [a, b].each_index.filter_map do |i|
        "H_line_preserves_types:#{LineChange::PATH}:#{5 + i}" unless [a, b][i]
      end
      raise "unexpected dependencies" unless rows.last.fetch("hypotheses").sort == expected
      [[a, b], rows]
    end
    [0, 1].each do |index|
      order = [[false, false], [index.zero?, index == 1], [true, true]]
      order.each_cons(2).with_index do |(before, after), step|
        delta = DerivedChanges.compare(reports.fetch(before), reports.fetch(after))
        line = 5 + before.zip(after).index { |x, y| x != y }
        # Editing the last expression can introduce a new typed decision.
        # Keep it separate from matches present at the common starting point.
        expected = step.zero? ? [] : %w[label price]
        baseline = DerivedChanges.compare(reports.fetch(order.first), reports.fetch(after))
        raise "unexpected initial gain" unless baseline.fetch(:gained).map { _1.fetch(:key).last }.sort == expected
        expected_step = index == 1 && step == 1 ? %w[label price touch] : expected
        names = delta.fetch(:gained).map { _1.fetch(:key).last }.sort
        raise "unexpected step gain: #{delta.inspect}" unless names == expected_step
        raise "lost matches" unless delta.fetch(:lost_matches).empty?
        puts JSON.generate(order: index, original_matches: baseline.fetch(:count), fixed: "#{LineChange::PATH}:#{line}", **delta)
      end
    end
  end
end

LineDependencies.experiment if $PROGRAM_NAME == __FILE__
