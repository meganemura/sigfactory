# frozen_string_literal: true

# Infer an interval for presence. All points use non-nil membership tokens.
def value(coeffs, n)
  a, b, c = coeffs
  a * n * n + b * n + c
end

def fits?(pair, point)
  n, i, present = point
  (value(pair.first, n) <= i && i < value(pair.last, n)) == present
end

points = (0..6).flat_map do |n|
  xs = Array.new(n, :row)
  (-8..8).map { |i| [n, i, !xs[i].nil?] }
end

polys = (-2..2).to_a.repeated_permutation(3).to_a
all = polys.product(polys)
warn "initial #{all.size}"
[0, 1, 2, 3].each do |maximum|
  train = points.select { |n, _, _| n <= maximum }
  pool = all.select { |pair| train.all? { fits?(pair, _1) } }
  warn "through length #{maximum}: #{pool.size}"
end

pool = all
chosen = []
while pool.size > 1
  # Select the most balanced split without consulting its label.
  point = points.max_by do |n, i, _|
    yes = pool.count { |pair| fits?(pair, [n, i, true]) }
    [yes, pool.size - yes].min
  end
  before = pool.size
  pool = pool.select { fits?(_1, point) }
  raise unless pool.size.between?(1, before - 1)
  chosen << point
  warn "#{point} -> #{pool.size}"
end
raise unless points.all? { fits?(pool.fetch(0), _1) }
warn "solution #{pool.first.inspect}, unused #{points.size - chosen.size}"
# Post hoc compression only. Score examples against the known winner.
rivals = all - pool
masks = chosen.map do |point|
  rivals.map { |pair| fits?(pair, point) ? "0" : "1" }.join.to_i(2)
end
required = (1 << rivals.size) - 1
(1..chosen.size).each do |size|
  winners = chosen.each_index.to_a.combination(size).select do |ids|
    ids.reduce(0) { |bits, id| bits | masks[id] } == required
  end
  next if winners.empty?

  warn "within transcript: #{winners.size} minima of size #{size}, e.g. #{chosen.values_at(*winners.first)}"
  break
end
puts File.read(File.join(__dir__, "IndexModel.txt"))
lo, hi = pool.first.map do |a, b, c|
  "(#{a}) * n * n + (#{b}) * n + (#{c})"
end
puts <<~LEAN
  def discovered (n i : Int) : Prop := #{lo} ≤ i ∧ i < #{hi}

  theorem exact_presence (xs : List Bool) (i : Int) :
      discovered xs.length i ↔ lookup xs i ≠ .absent := by
    have h := lookup_cases xs i false (by simp)
    simp only [discovered, Int.zero_mul, Int.zero_add, Int.add_zero, Int.one_mul,
      Int.neg_mul]
    grind

  #print axioms exact_presence
LEAN
