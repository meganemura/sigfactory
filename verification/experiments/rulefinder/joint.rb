# frozen_string_literal: true

# Fix two sites from distinct flags, in source order. Other flags choose
# one of two regions (0 before, 1 between, 2 after).
edges = [0, 1, 2].repeated_combination(2).to_a
def summary(edges)
  (0..2).flat_map do |j|
    [edges.count { |e| e == [j, j] }, edges.count { |e| e.include?(j) }]
  end
end

def tests(bounds, target)
  bounds.each_slice(2).zip(target).flat_map { |(lo, hi), k| [lo <= k, k <= hi] }
end

samples = (0..3).flat_map do |n|
  edges.repeated_combination(n).flat_map do |es|
    bounds = summary(es)
    outcomes = [[]].product(*es).map { |_, *zones| (0..2).map { |j| zones.count(j) } }
    (0..n).flat_map do |p|
      (0..n-p).map do |q|
        target = [p, q, n-p-q]
        [tests(bounds, target), outcomes.include?(target)]
      end
    end
  end
end
# Learn positive conjunctions. The three counts must sum to the number of other flags.
fits = (0..6).flat_map { |n| (0..5).to_a.combination(n).to_a }.select do |ids|
  samples.all? { |facts, label| facts.values_at(*ids).all? == label }
end
warn "#{samples.size} training fits #{fits.inspect}"
raise unless fits.one?

def layouts(sites)
  return [[]] if sites.empty?

  a, *others = sites
  others.flat_map { |b| layouts(others - [b]).map { |rest| [[a, b]] + rest } }
end

stats = Hash.new(0)
witness = nil
n = 5
layouts((0...2*n).to_a).each do |pairs|
  worlds = pairs.first.product(*pairs.drop(1)).map do |picked|
    (0...2*n).filter_map { |k| k if picked.include?(k) }
  end
  (0...n).to_a.combination(2) do |i, j|
    actual = worlds.map { |w| w.values_at(i, j) }.uniq
    marginal = actual.transpose.map(&:uniq)
    marginal.first.product(marginal.last).each do |a, b|
      stats[:cartesian] += 1
      next if a >= b || pairs.include?([a, b])

      stats[:ordered] += 1
      other = pairs.reject { |p| p.include?(a) || p.include?(b) }
      regions = other.map { |p| p.map { |k| k < a ? 0 : k < b ? 1 : 2 } }
      facts = tests(summary(regions), [i, j-i-1, n-j-1])
      feasible = facts.values_at(*fits.first).all?
      raise unless feasible == actual.include?([a, b])
      stats[:joint] += 1 if feasible
      witness ||= [pairs, [i, j], [a, b], facts] unless feasible
    end
    stats[:actual] += actual.size
  end
end
raise unless stats[:actual] == stats[:joint]
warn stats.inspect
warn "spurious ordered pair #{witness.inspect}"

facts = ["a ≤ p", "p ≤ a + u + v", "b ≤ q", "q ≤ b + u + w", "c ≤ r", "r ≤ c + v + w"]
puts <<~LEAN
  def learned (a b c u v w p q r : Nat) : Prop :=
    #{facts.values_at(*fits.first).join(" ∧ ")}
LEAN
puts DATA.read
__END__

-- a,b,c count forced choices. u,v,w connect regions 01,02,12.
def realize (a b c u v w p q r : Nat) : Prop :=
  ∃ x y z : Nat, x ≤ u ∧ y ≤ v ∧ z ≤ w ∧
    p = a + x + y ∧ q = b + (u-x) + z ∧ r = c + (v-y) + (w-z)

theorem joint_exact (a b c u v w p q r : Nat)
    (total : p + q + r = a + b + c + u + v + w) :
    learned a b c u v w p q r ↔ realize a b c u v w p q r := by
  unfold learned realize
  constructor
  · intro h
    let x := max (p-a-v) (u+b-q)
    have hx : x ≤ u ∧ x ≤ p-a ∧ u-x ≤ q-b := by unfold x; omega
    refine ⟨x, p-a-x, q-b-(u-x), ?_⟩
    unfold x at *
    omega
  · rintro ⟨x, y, z, h⟩
    omega

theorem tuple_guard {S V : Type} (counts : S → Nat × Nat × Nat × Nat × Nat × Nat)
    (p q r : Nat) (value : S → V) (P : V → Prop)
    (total : ∀ s, let (a,b,c,u,v,w) := counts s; p + q + r = a + b + c + u + v + w) :
    (∀ s, (let (a,b,c,u,v,w) := counts s; learned a b c u v w p q r) → P (value s)) ↔
    (∀ s, (let (a,b,c,u,v,w) := counts s; realize a b c u v w p q r) → P (value s)) := by
  apply forall_congr'
  intro s
  have t := total s
  obtain ⟨a,b,c,u,v,w,e⟩ : ∃ a b c u v w, counts s = (a,b,c,u,v,w) := by
    exact ⟨_, _, _, _, _, _, rfl⟩
  simp only [e] at *
  rw [joint_exact a b c u v w p q r t]

#print axioms tuple_guard
