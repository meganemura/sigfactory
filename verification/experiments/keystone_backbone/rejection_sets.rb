# frozen_string_literal: true

module RejectionSets
  module_function

  def disjoint?(line)
    line.combination(2).all? { |a, b| (a & b).zero? }
  end

  def misses(m)
    return enum_for(__method__, m) unless block_given?
    full = (1 << m) - 1
    masks = (1..full).to_a
    strong = masks.repeated_permutation(3).select { disjoint?(_1) }
    # Row zero is the unique real type. Restore all three positions in counts.
    strong.each do |a|
      masks.repeated_permutation(3) do |b|
        yield [[0, 0, 0], a, b]
        yield [[0, 0, 0], b, a] unless disjoint?(b)
      end
    end
    strong.product(strong) do |a, b|
      choices = a.zip(b).map do |x, y|
        (x & y).zero? ? [0] + masks.select { |z| (z & (x | y)).zero? } : [0]
      end
      choices.first.product(*choices.drop(1)) do |survivor|
        yield [survivor, a, b] if survivor.include?(0) && survivor.any?(&:positive?)
      end
    end
  end

  def collisions(matrix, i, j)
    row = matrix[i].include?(0) ? 0 : matrix[i].reduce(:|)
    col = matrix.map { |r| r[j] }
    column = col.include?(0) ? 0 : col.reduce(:|)
    (row | column) & ~matrix[i][j]
  end

  def measure(m)
    absent = ((1 << m) - 1)**3
    present = (1 << (3 * m)) - absent
    counts = Hash.new(0)
    counts[:empty] = absent**3
    counts[:alternative] = present**3 + 3 * absent * present**2
    misses(m).each do |matrix|
      counts[:extra] += 3
      feedback = matrix.first.any?(&:positive?)
      if feedback
        counts[:feedback] += 3
        matrix.each_index do |i|
          matrix[i].each_index do |j|
            next if matrix[i][j].zero?
            fixes = collisions(matrix, i, j).digits(2).sum
            counts[:fixed] += 3 * fixes
            counts[:persists] += 3 * (m - matrix[i][j].digits(2).sum - fixes)
          end
        end
        counts[:multiple] += 3 if matrix.flatten.any? { |v| v.digits(2).sum > 1 }
      end
      matrix.each_with_index do |row, i|
        row.each do |mask|
          holes = mask.digits(2).sum
          counts[i != 0 && holes == 1 ? :lost : :kept] += 3 * holes
        end
      end
    end
    counts[:forward] = 3 * present * absent**2 - counts[:extra]
    counts
  end
end

[3, 4].each { |m| p RejectionSets.measure(m) } if $PROGRAM_NAME == __FILE__
