# frozen_string_literal: true

# One row per normal outcome. Keep correlations until a whole assignment is known.
class Shop
  def initialize(n, drop: nil, gap: false, conflict: false, seed: false, extra: [])
    tags = (0...n).to_a
    @domains = [tags, tags, tags, %i[String Integer]]
    pairs = tags.product(tags)
    same = pairs.select { |x, y| x == y }
    outcomes = pairs.map { |x, z| [x, z, x == z ? :String : :Integer] }
    outcomes << [n - 1, n - 1, :Integer] if gap
    extra.each { |x, z| outcomes << [x, z, x == z ? :Integer : :String] }
    @tables = { [0, 1] => same, [1, 2] => same, [0, 2, 3] => outcomes }
    @tables.delete(drop)
    @tables[[3]] = [[:Integer]] if conflict
    @tables[[0]] = [[0]] if seed
  end

  def closure
    domains = @domains.map(&:dup)
    loop do
      before = domains.map(&:size)
      @tables.each do |indices, rows|
        live = rows.select { |row| indices.each_with_index.all? { |i, j| domains[i].include?(row[j]) } }
        indices.each_with_index { |i, j| domains[i] &= live.map { |row| row[j] } }
      end
      return domains if domains.map(&:size) == before
    end
  end

  def search(domains, budget, prefix = [])
    return :cut if budget[0].zero?
    budget[0] -= 1
    @tables.each do |indices, rows|
      next unless indices.max < prefix.size
      return nil unless rows.include?(prefix.values_at(*indices))
    end
    return prefix if prefix.size == domains.size

    domains[prefix.size].each do |value|
      answer = search(domains, budget, prefix + [value])
      return answer if answer
    end
    nil
  end

  def measure(limit = 10000)
    # Independent exhaustive oracle, used only to check completed answers.
    models = @domains.first.product(*@domains.drop(1)).select do |row|
      @tables.all? { |indices, rows| rows.include?(row.values_at(*indices)) }
    end
    local = closure
    witness = search(@domains, [limit])
    raise unless witness == :cut || witness == models.first
    labels = @domains.each_index.map do |i|
      next :cut if witness == :cut
      next :unsat unless witness
      challenge = @domains.dup
      challenge[i] -= [witness[i]]
      other = search(challenge, [limit])
      next :cut if other == :cut
      raise unless other == models.find { |row| row[i] != witness[i] }
      raise unless (models.map { |row| row[i] } - local[i]).empty?
      next :alternative if other
      local[i].one? ? :local : :extra
    end
    [models.size, labels]
  end
end

if $PROGRAM_NAME == __FILE__
  (2..8).each do |n|
    [ {}, { gap: true }, { drop: [0, 1] }, { drop: [1, 2] }, { drop: [0, 2, 3] },
      { conflict: true }, { seed: true } ].each do |options|
      count, labels = Shop.new(n, **options).measure
      expected = if options.empty?
                   [:alternative] * 3 + [:extra]
                 elsif options[:conflict]
                   [:unsat] * 4
                 elsif options[:seed]
                   [:local] * 4
                 else
                   [:alternative] * 4
                 end
      raise unless labels == expected
      p [n, options, count, labels] if n == 2
    end
    raise unless Shop.new(n).measure(5).last == [:cut] * 4
  end
end

if $PROGRAM_NAME == __FILE__
  tags = (0..2).to_a
  pairs = tags.product(tags)
  totals = Hash.new(0)
  (0..pairs.size).each do |size|
    pairs.combination(size) do |extra|
      count, labels = Shop.new(3, extra: extra).measure
      diagonal = extra.count { |x, z| x == z }
      raise unless count == 3 + diagonal
      raise unless labels.take(3) == [:alternative] * 3
      raise unless labels.last == (diagonal.zero? ? :extra : :alternative)
      totals[labels.last] += 1
    end
  end
  p totals
end
