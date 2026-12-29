# frozen_string_literal: true

# A probe reveals only a Boolean. Keep hits out of the experiment.
inputs = (0..3).to_a.product((-7..7).to_a).reject { |n, i| (-n...n).cover?(i) }
tests = %i[== <].product((-2..2).to_a)
models = (-2..2).to_a.repeated_permutation(4).to_a
probes = inputs.product(tests).to_h do |(n, i), (op, k)|
  answer = Array.new(n, :stock).fetch(i) { |x| x.public_send(op, k) }
  raise unless [true, false].include?(answer)
  mask = models.map do |a, b, c, d|
    y = a * i + b * n + c + (i.negative? ? d * n : 0)
    y.public_send(op, k) == answer ? "1" : "0"
  end.join.to_i(2)
  [[n, i, op, k, answer], mask]
end

winner = probes.values.reduce(:&)
raise unless winner.positive? && (winner & (winner - 1)).zero?
warn "winner #{models[-winner.bit_length]} from #{probes.size} possible probes"

# Collapse probes by their surviving model sets. Supersets cannot help minimize count.
def shortest(table, winner)
  masks = table.values.uniq
  minimal = masks.reject { |m| masks.any? { |s| s != m && (m & s) == s } }
  warn "#{masks.size} distinct masks, #{minimal.size} undominated"
  (1..minimal.size).each do |k|
    found = minimal.combination(k).find { |ms| ms.reduce(:&) == winner }
    return found.map { table.key(_1) } if found
  end
  raise "not identifiable"
end

grouped = probes.group_by { |(_, _, op, k, _), _| [op, k] }.transform_values { _1.map(&:last).reduce(:&) }
warn "fewest predicate forms #{shortest(grouped, winner).inspect}"
chosen = shortest(probes, winner)
warn "fewest individual probes #{chosen.inspect}"

def fits?(coeffs, probe)
  a, b, c, d = coeffs
  n, i, op, k, answer = probe
  (a * i + b * n + c + (i.negative? ? d * n : 0)).public_send(op, k) == answer
end

larger = (-3..3).to_a.repeated_permutation(4).select { |m| chosen.all? { fits?(m, _1) } }
warn "radius three survivors #{larger.inspect}"
extra = probes.keys.find do |p|
  p[2] == :== && p.last && larger.one? { |m| fits?(m, p) }
end
raise unless extra
warn "extra #{extra.inspect}"
def premise(probe)
  n, i, op, k, answer = probe
  relation = op == :== ? "=" : "<"
  "(#{answer ? '' : '¬'}(arg a b c d (#{n}) (#{i}) #{relation} (#{k})))"
end

puts <<~LEAN
  def arg (a b c d n i : Int) : Int :=
    a * i + b * n + c + (if i < 0 then d * n else 0)
LEAN
[chosen, chosen + [extra]].each_with_index do |sample, j|
  bounds = j.zero? ? %w[a b c d].map { |x| "(-2 ≤ #{x} ∧ #{x} ≤ 2)" } : []
  hypotheses = bounds + sample.map { premise(_1) }
  puts <<~LEAN
    theorem identify_#{j} (a b c d : Int) :
        #{hypotheses.join(" → ")} →
        a = 1 ∧ b = 0 ∧ c = 0 ∧ d = 0 := by
      simp [arg]
      omega
    #print axioms identify_#{j}
  LEAN
end

# A nonzero integer kernel vector gives an indistinguishable competitor,
# even if all three observations reveal exact integers.
def kernel_vector(points)
  rows = points.map { |n, i| [i, n, 1, i.negative? ? n : 0].map(&:to_r) }
  pivots = []
  4.times do |j|
    k = (pivots.size...rows.size).find { |r| !rows[r][j].zero? }
    next unless k

    pivot = rows.delete_at(k)
    normalized = pivot.map { |x| x / pivot[j] }
    rows.insert(pivots.size, normalized)
    rows.each_with_index do |row, r|
      next if r == pivots.size

      factor = row[j]
      rows[r] = row.zip(normalized).map { |x, y| x - factor * y }
    end
    pivots << j
  end
  free = ((0..3).to_a - pivots).first
  delta = Array.new(4, 0)
  delta[free] = 1
  pivots.each_with_index { |j, r| delta[j] = -rows[r][free] }
  scale = delta.map(&:denominator).reduce(:lcm)
  delta.map { |x| (x * scale).to_i }
end

count = 0
inputs.combination(3) do |points|
  delta = kernel_vector(points)
  raise if delta.all?(&:zero?)
  competitor = [1, 0, 0, 0].zip(delta).map(&:sum)
  raise unless points.all? { |n, i| fits?(competitor, [n, i, :==, i, true]) }
  count += 1
end
warn "triples with verified alternative: #{count}"
