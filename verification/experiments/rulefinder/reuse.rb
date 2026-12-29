# frozen_string_literal: true

require_relative "query_space"

def facts(n, m, i)
  [n == m, i.negative?, (-n...n).cover?(i), (-m...m).cover?(i)]
end

rows = (0..3).to_a.repeated_permutation(2).flat_map do |n, m|
  (-4..4).map do |i|
    a, b = [n, m].map { |size| (0...size).to_a.values_at(i).first }
    [facts(n, m, i), a == b ? :same : :changed]
  end
end
guards = QuerySpace.infer(rows.uniq).select { |_, tags| tags == [:same] }.keys
warn "#{rows.size} training #{guards.inspect}"

stats = Hash.new(0)
(4..8).to_a.combination(2) do |n, m|
  left, right = [n, m].map { |size| (0...size).to_a }
  (-9..9).to_a.repeated_permutation(3) do |js|
    a = left.values_at(*js)
    b = right.values_at(*js)
    reuse = js.all? { |i| guards.any? { |cube| QuerySpace.matches?(cube, facts(n, m, i)) } }
    raise unless reuse == (a == b)

    stats[:tested] += 1
    stats[:same] += 1 if reuse
    stats[:hit_only_errors] += 1 if !reuse && a.map(&:nil?) == b.map(&:nil?)
    stats[:plan_only_errors] += 1 if !reuse && a.compact.uniq.sort == b.compact.uniq.sort
  end
end
warn stats.inspect

terms = guards.map do |cube|
  names = ["n = m", "i < 0", "valid n i", "valid m i"]
  cube.zip(names).filter_map { |b, f| "(#{b ? '' : '¬'}(#{f}))" unless b.nil? }.join(" ∧ ")
end
puts <<~LEAN
  def valid (n : Nat) (i : Int) : Prop := -(n : Int) ≤ i ∧ i < n
  def reuse (n m : Nat) (i : Int) : Prop :=
    #{terms.map { "(#{_1})" }.join(" ∨\n  ")}
LEAN
puts DATA.read
__END__

theorem reuse_exact (n m : Nat) (i : Int) :
    reuse n m i ↔ addr n i = addr m i := by
  simp only [reuse, valid, addr, Int.one_mul, Int.zero_mul, Int.add_zero]
  split <;> split <;> split <;> simp <;> omega

theorem reuse_list (n m : Nat) (js : List Int) :
    (∀ i ∈ js, reuse n m i) ↔ js.map (addr n) = js.map (addr m) := by
  simp only [reuse_exact, List.map_eq_map_iff]

theorem reuse_replay {V : Type} (xs : List V) (n : Nat) (js : List Int)
    (ok : ∀ i ∈ js, reuse n xs.length i) :
    replay n js (fun k => xs[k]?) = js.map (slot xs) := by
  apply List.map_congr_left
  intro i hi
  rw [(reuse_exact _ _ _).mp (ok i hi), address_eq]

#print axioms reuse_replay

theorem endpoints_suffice (lo hi : Nat) (js : List Int) (h : lo ≤ hi) :
    (∀ i ∈ js, reuse lo hi i) ↔
    ∀ n : Nat, lo ≤ n → n ≤ hi → js.map (addr lo) = js.map (addr n) := by
  constructor
  · intro ok n l u
    apply (reuse_list _ _ _).mp
    intro i mem
    have hs := ok i mem
    unfold reuse valid at *
    omega
  · intro all
    exact (reuse_list lo hi js).mpr (all hi h (Nat.le_refl _))

#print axioms endpoints_suffice
