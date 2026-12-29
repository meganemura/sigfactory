# frozen_string_literal: true

module TypeCores
  module_function

  BITS = [1, 2, 4].freeze
  PERMS = BITS.permutation.to_a.freeze

  # One exact solution at (0,0), three inputs. Each impossible type
  # needs all three inputs, hence a permutation of the three bits.
  def cores(rows)
    pool = (1...rows.size).select { |i| rows[i].reduce(:|) == 7 }
    minimal = []
    (2..pool.size).each do |size|
      pool.combination(size) do |subset|
        next if minimal.any? { |core| (core - subset).empty? }
        if [1, 2].all? { |j| subset.reduce(rows[0][j]) { |mask, i| mask | rows[i][j] } == 7 }
          minimal << subset
        end
      end
    end
    minimal
  end

  def measure(n)
    counts = Hash.new(0)
    # A nonpermutation has 21 possible patterns with identical effect.
    (PERMS + [[1, 1, 1]]).repeated_combination(n - 1) do |pool|
      weight = (1...n).reduce(:*)
      pool.tally.each_value { |v| weight /= (1..v).reduce(:*) }
      weight *= 21**pool.count([1, 1, 1])
      BITS.repeated_permutation(2) do |tail|
        family = cores([[7] + tail] + pool)
        if family.empty?
          counts[:forward] += weight
          next
        end
        counts[:extra] += weight
        counts[family.first.size] += weight
        counts[:disjoint] += weight if family.combination(2).any? { |a, b| (a & b).empty? }
        counts[:mixed] += weight if family.first.size != family.last.size
        counts[:lost] += weight * 3 * (n - 1)
        counts[:kept] += weight * 2
      end
    end
    counts
  end
end

[4, 5].each { |n| p TypeCores.measure(n) } if $PROGRAM_NAME == __FILE__
