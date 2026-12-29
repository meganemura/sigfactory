# frozen_string_literal: true

# Infer the signed index translation separately on either side of zero.
def address(expr, i, n)
  a, b, c = expr
  j = a * i + b * n + c
  j if (0...n).cover?(j)
end

forms = (-2..2).to_a.repeated_permutation(3).to_a
fits = [false, true].map do |neg|
  data = (0..3).flat_map do |n|
    xs = (0...n).to_a
    (-5..5).select { |i| i.negative? == neg }.map { |i| [n, i, xs.values_at(i).first] }
  end
  models = forms.select { |expr| data.all? { |n, i, value| address(expr, i, n) == value } }
  raise unless models.one?
  models.first
end
warn "address models #{fits.inspect}"

def layouts(sites)
  return [[]] if sites.empty?

  a, *rest = sites
  rest.flat_map { |b| layouts(rest - [b]).map { |tail| [[a, b]] + tail } }
end

# Fix the source sites, then check the inferred constraints of round 36.
def feasible?(pairs, indices, sources)
  return false unless sources == sources.uniq.sort

  free = pairs.reject { |p| p.intersect?(sources) }
  return false unless free.length + indices.length == pairs.length

  gaps = [-1, *indices, pairs.length].each_cons(2).map { |a, b| b - a - 1 }
  zones = free.map { |edge| edge.map { |site| sources.count { |x| x < site } } }
  (1...(1 << gaps.length) - 1).all? do |mask|
    need = gaps.each_index.sum { |k| mask[k] * gaps[k] }
    zones.count { |a, b| mask[a] == 1 && mask[b] == 1 } <= need
  end
end

n = 4
requests = (-5..5).to_a.repeated_permutation(3).map do |js|
  mapped = js.map { |i| address(fits[i.negative? ? 1 : 0], i, n) }
  [js, mapped, mapped.compact.uniq.sort]
end
stats = Hash.new(0)
layouts((0...2*n).to_a).each do |pairs|
  worlds = pairs.first.product(*pairs.drop(1)).map do |kept|
    (0...2*n).filter_map { |i| i if kept.include?(i) }
  end
  cache = {}
  requests.each do |js, mapped, indices|
    tuples = cache[indices] ||= (0...2*n).to_a.combination(indices.size).select do |sources|
      feasible?(pairs, indices, sources)
    end
    predicted = tuples.map do |sources|
      table = indices.zip(sources).to_h
      mapped.map { |key| key.nil? ? nil : table.fetch(key) }
    end
    actual = worlds.map { |xs| xs.values_at(*js) }.uniq
    raise unless predicted.size == actual.size && (actual - predicted).empty?
    stats[:queries] += 1
    stats[:tuples] += predicted.size
    stats[:aliased] += 1 if mapped.compact.size > indices.size
    stats[:missing] += 1 if mapped.include?(nil)
    stats[:wrap_error] += 1 if worlds.first.values_at(*js.map { |i| i % n }) != actual.first
  end
  stats[:plans] += cache.size
end
warn stats.inspect

def term(expr)
  a, b, c = expr
  "(#{a}) * i + (#{b}) * (n : Int) + (#{c})"
end
puts File.read(File.join(__dir__, "NullableModel.txt"))
puts <<~LEAN
  def addr (n : Nat) (i : Int) : Option Nat :=
    let j := if i < 0 then #{term(fits.last)} else #{term(fits.first)}
    if j < 0 ∨ j ≥ (n : Int) then none else some j.toNat
LEAN
puts DATA.read
__END__

def plan (n : Nat) (js : List Int) : List Nat :=
  (js.filterMap (addr n)).eraseDups.mergeSort

def replay {V : Type} (n : Nat) (js : List Int) (table : Nat → Option V) :=
  js.map (fun i => (addr n i).bind table)

theorem address_eq {V : Type} (xs : List V) (i : Int) :
    (addr xs.length i).bind (fun k => xs[k]?) = slot xs i := by
  simp only [addr, slot, Int.one_mul, Int.zero_mul, Int.add_zero]
  generalize (if i < 0 then i + (xs.length : Int) else i) = j
  by_cases neg : j < 0
  · simp [neg]
  by_cases high : j ≥ (xs.length : Int)
  · simp [high, neg, List.getElem?_eq_none (show xs.length ≤ j.toNat by omega)]
  · simp [neg, high]

theorem replay_exact {V : Type} (xs : List V) (js : List Int)
    (table : Nat → Option V) (ok : ∀ k ∈ plan xs.length js, table k = xs[k]?) :
    replay xs.length js table = js.map (slot xs) := by
  apply List.map_congr_left
  intro i hi
  rw [← address_eq]
  cases e : addr xs.length i with
  | none => rfl
  | some k =>
    apply ok
    simp only [plan, List.mem_mergeSort, List.mem_eraseDups, List.mem_filterMap]
    exact ⟨i, hi, e⟩

theorem tuple_exact {V : Type} (possible : List V → Prop) (n : Nat)
    (size : ∀ xs, possible xs → xs.length = n) (js : List Int) (out : List (Option V)) :
    (∃ xs, possible xs ∧ js.map (slot xs) = out) ↔
    ∃ table, (∃ xs, possible xs ∧ ∀ k ∈ plan n js, table k = xs[k]?) ∧
      replay n js table = out := by
  constructor
  · rintro ⟨xs, hx, rfl⟩
    rw [← size xs hx]
    exact ⟨fun k => xs[k]?, ⟨xs, hx, fun _ _ => rfl⟩, replay_exact xs js _ (fun _ _ => rfl)⟩
  · rintro ⟨table, ⟨xs, hx, agree⟩, h⟩
    rw [← size xs hx] at agree h
    exact ⟨xs, hx, (replay_exact xs js table agree).symm.trans h⟩

#print axioms tuple_exact
