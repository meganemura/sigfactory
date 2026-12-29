# frozen_string_literal: true

# Columns are pre-state, pre-label, post-state and post-label.
# Surviving guards require equal codes on each side of the callback.
module ChangingLabels
  module_function

  UNIVERSE = [0, 1].repeated_permutation(4).to_a.freeze
  LIVE = UNIVERSE.select { |x, t, y, u| x == t && y == u }.freeze
  SEPARATE = [[0, 2], [1], [3]].freeze
  PAIRS = (0..3).to_a.combination(2).to_a.freeze
  TRIPLES = (0..3).to_a.combination(3).to_a.freeze

  def exact(rows)
    rows.filter_map { |x, t, y, u| u if x == t && y == u }.uniq.sort
  end

  # Propagate unary domains to quiescence on the original tables.
  def local(rows)
    before = after = [0, 1]
    loop do
      live = rows.select { |x, t, y, u| before.include?(x) && before.include?(t) && after.include?(y) && after.include?(u) }
      left = live.map(&:first) & live.map { _1[1] }
      right = live.map { _1[2] } & live.map(&:last)
      return after.sort if left.size == before.size && right.size == after.size
      before, after = left, right
    end
  end

  # Rejoin the listed projections before asking the output question.
  def projected(rows, scopes)
    LIVE.filter_map do |point|
      point.last if scopes.all? do |indices|
        rows.any? { |row| indices.all? { |i| row[i] == point[i] } }
      end
    end.uniq.sort
  end

  def deterministic
    counts = Hash.new(0)
    inputs = [0, 1].repeated_permutation(2).to_a
    inputs.repeated_permutation(inputs.size) do |outputs|
      rows = inputs.zip(outputs).map { |pre, post| pre + post }
      labels = exact(rows)
      raise unless labels == projected(rows, [[0, 1, 2], [0, 1, 3]])
      kind = if labels.empty?
               :empty
             elsif labels.size == 2
               :alternative
             else
               local(rows).size == 1 ? :forward : :extra
             end
      counts[kind] += 1
      counts[:pair_loss] += 1 if labels.size == 1 && projected(rows, PAIRS).size > 1
    end
    counts
  end

  def measure

    counts = Hash.new(0)
    (0..UNIVERSE.size).each do |size|
      UNIVERSE.combination(size) do |rows|
        labels = exact(rows)
        forward = local(rows)
        raise unless (labels - forward).empty?
        if labels.empty?
          counts[:empty] += 1
        elsif labels.size > 1
          counts[:alternative] += 1
        else
          kind = forward.size == 1 ? :forward : :extra
          counts[kind] += 1
          [SEPARATE, PAIRS, TRIPLES].zip(%i[separate pairs triples]).each do |scopes, name|
            answer = projected(rows, scopes)
            raise unless (labels - answer).empty?
            counts[[kind, name]] += 1 if answer.size > 1
          end
          next unless kind == :extra
          counts[:changes] += 1 if rows.any? { |x, t, y, u| x == t && y == u && t != u }
          (UNIVERSE - rows).each do |point|
            lost = exact(rows + [point]).size > 1
            raise unless lost == (LIVE.include?(point) && point.last != labels.first)
            counts[lost ? :lost : :kept] += 1
          end
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p ChangingLabels.measure
  p ChangingLabels.deterministic
end
