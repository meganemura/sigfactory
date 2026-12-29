# frozen_string_literal: true

# Pair sites by shared flag. Exactly one member of each pair emits.
def pairings(indices)
  return [[]] if indices.empty?

  x, *rest = indices
  rest.flat_map { |y| pairings(rest - [y]).map { |ps| [[x, y]] + ps } }
end

def traces(pairs)
  [0, 1].repeated_permutation(pairs.size).map do |flags|
    chosen = pairs.zip(flags).map { |pair, bit| pair.fetch(bit) }
    (0...2 * pairs.size).filter_map { |i| i if chosen.include?(i) }
  end
end

def features(pairs, site)
  others = pairs.reject { |pair| pair.include?(site) }
  [2, 1, 0].map { |k| others.count { |pair| pair.count { _1 < site } == k } } + [1]
end

def evaluate(expr, facts)
  expr.zip(facts).sum { |a, x| a * x }
end

samples = (1..3).flat_map do |n|
  pairings((0...2 * n).to_a).flat_map do |pairs|
    lists = traces(pairs)
    (0...2 * n).map do |site|
      names = (-n...n).select { |i| lists.any? { |xs| xs.fetch(i) == site } }
      [features(pairs, site), names]
    end
  end
end
expressions = (-2..2).to_a.repeated_permutation(4).to_a
fits = [false, true].map do |negative|
  %i[min max].map do |op|
    candidates = expressions.select do |expr|
      samples.all? do |facts, names|
        evaluate(expr, facts) == names.select { _1.negative? == negative }.public_send(op)
      end
    end
    raise unless candidates.one?
    candidates.first
  end
end
warn "#{samples.size} training sites: #{fits.inspect}"

n = 4
stats = Hash.new(0)
pairings((0...2 * n).to_a).each do |pairs|
  lists = traces(pairs)
  sites = (0...2 * n).to_a
  bounds = sites.map do |site|
    facts = features(pairs, site)
    fits.map { |lo, hi| evaluate(lo, facts)..evaluate(hi, facts) }
  end
  (-n...n).each do |i|
    actual = lists.map { |xs| xs.fetch(i) }.uniq.sort
    predicted = sites.select { |site| bounds[site].any? { _1.cover?(i) } }
    raise unless actual == predicted
    [true, false].repeated_permutation(sites.size) do |types|
      stats[:cases] += 1
      safe = actual.all? { |j| types[j] }
      stats[:safe] += 1 if safe
      stats[:global] += 1 if types.all?
      stats[:one_world_wrong] += 1 if types[lists.first.fetch(i)] && !safe
    end
  end
end
warn stats.inspect

def lean(expr)
  expr.zip(["before ps", "across ps", "after ps", "1"]).map { |a, x| "(#{a}) * (#{x})" }.join(" + ")
end
terms = fits.map { |lo, hi| "(#{lean(lo)} ≤ i ∧ i ≤ #{lean(hi)})" }
puts <<~LEAN
  inductive Place where
    | early | split | late
    deriving DecidableEq

  def before (ps : List Place) : Int := ps.count .early
  def across (ps : List Place) : Int := ps.count .split
  def after (ps : List Place) : Int := ps.count .late

  def learned (ps : List Place) (i : Int) :=
    #{terms.join(" ∨\n  ")}

LEAN
puts DATA.read
__END__
-- Each entry describes a different flag after fixing the marked site's flag.
def rank : List Place → Int → Prop
  | [], k => k = 0
  | .early :: ps, k => rank ps (k - 1)
  | .split :: ps, k => rank ps k ∨ rank ps (k - 1)
  | .late :: ps, k => rank ps k

theorem ranks (ps : List Place) (k : Int) :
    rank ps k ↔ before ps ≤ k ∧ k ≤ before ps + across ps := by
  unfold before across
  induction ps generalizing k with
  | nil => simp [rank]; omega
  | cons p ps ih =>
    cases p <;> simp [rank, ih] <;> omega

theorem partition (ps : List Place) :
    before ps + across ps + after ps = ps.length := by
  unfold before across after
  induction ps with
  | nil => rfl
  | cons p ps ih => cases p <;> simp <;> omega

theorem exact_names (ps : List Place) (i : Int) :
    learned ps i ↔ ∃ k, rank ps k ∧ (i = k ∨ i = k - (ps.length + 1 : Int)) := by
  have h := partition ps
  simp only [ranks]
  conv => lhs; simp [learned]
  constructor
  · rintro (hp | hn)
    · exact ⟨i, by omega⟩
    · exact ⟨i + ps.length + 1, by omega⟩
  · rintro ⟨k, hk, eq⟩
    omega

theorem exact_guard {Site : Type} (layout : Site → List Place) (P : Site → Prop) (i : Int) :
    (∀ s, learned (layout s) i → P s) ↔
    ∀ s k, rank (layout s) k → (i = k ∨ i = k - ((layout s).length + 1 : Int)) → P s := by
  simp only [exact_names]
  grind

#print axioms exact_guard
