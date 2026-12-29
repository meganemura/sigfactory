# frozen_string_literal: true

module PathTriples
  module_function

  PATHS = [0, 1].repeated_permutation(3).to_a.freeze
  TABLES = (0..8).flat_map { PATHS.combination(_1).to_a }.freeze
  CHAIN = [[0, 1], [1, 2]].freeze
  PAIRS = (CHAIN + [[0, 2]]).freeze

  def join(rows, pairs)
    pairs.reduce(PATHS) do |paths, indices|
      support = rows.map { _1.values_at(*indices) }
      paths.select { support.include?(_1.values_at(*indices)) }
    end
  end

  # For one requested path, each label independently has a real,
  # invented, or rejected witness. Combine the two ordered labels.
  def measure(pairs)
    summaries = TABLES.map { join(_1, pairs) }
    counts = Hash.new(0)
    counts[:changed] = TABLES.zip(summaries).count { |r, s| r != s }
    PATHS.each do |target|
      real = TABLES.count { _1.include?(target) }
      extra = TABLES.zip(summaries).select { |r, s| s.include?(target) && !r.include?(target) }
      rejected = TABLES.size - real - extra.size
      counts[:forward] += 2 * real * rejected
      counts[:extra] += 2 * real * extra.size
      counts[:alternative] += real**2
      counts[:empty] += (rejected + extra.size)**2
      counts[:masked] += (rejected + extra.size)**2 - rejected**2
      extra.each do |rows, _|
        counts[:minimum] = [counts.fetch(:minimum, 9), rows.size].min
        (PATHS - rows).each do |path|
          counts[path == target ? :lost : :kept] += 2 * real
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p PathTriples.measure(PathTriples::CHAIN)
  p PathTriples.measure(PathTriples::PAIRS)
end
