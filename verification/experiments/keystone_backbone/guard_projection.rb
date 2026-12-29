# frozen_string_literal: true

require_relative "changing_labels"

module GuardProjection
  module_function

  PAIRS = [0, 1].repeated_permutation(2).to_a.freeze
  CHECK = [[0, 0], [1, 1]].freeze
  TABLES = (0..4).flat_map { |size| PAIRS.combination(size).to_a }.freeze

  def rectangle(rows)
    rows.map(&:first).uniq.product(rows.map(&:last).uniq).sort
  end

  def labels(rows, guard)
    (rows & guard).map(&:last).uniq.sort
  end

  def compare(fibers, guard)
    actual = fibers.flatten(1).uniq
    expanded = fibers.flat_map { rectangle(_1) }.uniq
    exact = labels(actual, guard)
    forward = labels(expanded, guard)
    raise unless (exact - forward).empty?
    status = if exact.empty?
               :empty
             elsif exact.size > 1
               :alternative
             elsif forward.size == 1
               :forward
             else
               :extra
             end
    [status, exact, forward]
  end

  # Given only the separate marginals, retain labels forced in every
  # relation that has those marginals. Each row and column must occur.
  def forced(fibers, guard)
    fibers.flat_map do |rows|
      states = rows.map(&:first).uniq
      types = rows.map(&:last).uniq
      types.select do |type|
        accepted = states.select { |state| guard.include?([state, type]) }
        accepted == states || (types.size == 1 && !accepted.empty?)
      end
    end.uniq.sort
  end

  # Largest subrelation whose accepted labels are contained in wanted.
  # It must preserve all input-specific marginals and realize every label.
  def realizable?(summary, guard, wanted)
    retained = summary.map do |box|
      box.reject { |pair| guard.include?(pair) && !wanted.include?(pair.last) }
    end
    retained.map { rectangle(_1) } == summary && labels(retained.flatten(1), guard) == wanted.sort
  end

  def summaries

    groups = TABLES.product(TABLES).group_by { |fibers| fibers.map { rectangle(_1) } }
    counts = Hash.new(0)
    groups.each do |summary, choices|
      lower = forced(summary, CHECK)
      upper = labels(summary.flatten(1), CHECK)
      actual = choices.map { |fibers| labels(fibers.flatten(1), CHECK) }.uniq
      raise unless lower == actual.reduce(:&) && upper == actual.reduce(:|).sort
      counts[[:bounds, lower.size, upper.size]] += 1
      counts[:ambiguous] += 1 if actual.size > 1
      counts[:different_singletons] += 1 if actual.include?([0]) && actual.include?([1])
      counts[:missing_lower] += 1 unless actual.include?(lower)
    end
    counts
  end

  def measure

    counts = Hash.new(0)
    TABLES.product(TABLES).each do |fibers|
      status, exact, forward = compare(fibers, CHECK)
      counts[status] += 1
      counts[:fixed_guard] += 1 if exact == forward
      counts[:masked_empty] += 1 if exact.empty? && !forward.empty?
      each_exact = fibers.all? { labels(_1, CHECK) == labels(rectangle(_1), CHECK) }
      counts[:each_guard] += 1 if each_exact
      counts[:each_rectangular] += 1 if fibers.all? { _1 == rectangle(_1) }
      counts[:all_guards] += 1 if TABLES.all? { |guard| _, a, b = compare(fibers, guard); a == b }
      next unless status == :extra
      fibers.each_with_index do |rows, i|
        (PAIRS - rows).each do |row|
          larger = fibers.dup
          larger[i] = rows + [row]
          lost = compare(larger, CHECK).first == :alternative
          raise unless lost == (CHECK.include?(row) && !exact.include?(row.last))
          counts[lost ? :lost : :kept] += 1
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p GuardProjection.measure
  p GuardProjection.summaries
end
