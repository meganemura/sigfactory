# frozen_string_literal: true

require_relative "query_space"

values = [nil, false, :tea]
lists = (0..3).flat_map { |n| values.repeated_permutation(n).to_a }
cases = lists.product((-4..4).to_a, values, values, [true, false])
normal_only = 0
wrong_type = 0
calls = 0
rows = cases.map do |xs, i, normal, escaped, breaks|
  hit = (-xs.size...xs.size).cover?(i)
  yielded = []
  result = xs.fetch(i) do |arg|
    yielded << arg
    break escaped if breaks
    normal
  end
  raise unless yielded == (hit ? [] : [i])
  calls += yielded.size
  normal_only += 1 if xs.fetch(i, normal) != result
  wrong_type += 1 if (xs.fetch(i, normal) == :tea) != (result == :tea)
  facts = [xs.all?(:tea), hit, normal == :tea, escaped == :tea, breaks]
  [facts, result == :tea ? :inside : :outside]
end
rules = QuerySpace.infer(rows.uniq)
warn "cases=#{rows.size} block calls=#{calls} wrong normal-only=#{normal_only} changed-membership=#{wrong_type} rows=#{rows.uniq.size} guards=#{rules.size}"
puts File.read(File.join(__dir__, "NullableModel.txt"))
puts <<~LEAN
  def valid {V : Type} (xs : List V) (i : Int) : Prop :=
    -(xs.length : Int) ≤ i ∧ i < xs.length

  def blockFetch {V : Type} (xs : List V) (i : Int) (normal escaped : Int → V)
      (breaks : Int → Bool) : V :=
    (slot xs i).getD (if breaks i then escaped i else normal i)

  theorem block_cases {V : Type} (xs : List V) (i : Int) (normal escaped : Int → V)
      (breaks : Int → Bool) :
      let v := blockFetch xs i normal escaped breaks
      (valid xs i ∧ v ∈ xs) ∨
      (¬valid xs i ∧ ((breaks i = true ∧ v = escaped i) ∨
        (breaks i = false ∧ v = normal i))) := by
    unfold blockFetch valid
    rcases slot_spec xs i with ⟨h, out⟩ | ⟨lo, hi, x, mem, h⟩
    · rw [h]
      cases breaks i <;> simp <;> omega
    · rw [h]
      exact .inl ⟨⟨lo, hi⟩, mem⟩
LEAN
facts = ["∀ x ∈ xs, P x", "valid xs i", "P (normal i)", "P (escaped i)", "breaks i = true"]
rules.each_with_index do |(cube, target), k|
  warn "#{cube} => #{target}"
  guards = facts.zip(cube).filter_map { |f, b| "(#{b ? '' : '¬'}(#{f}))" unless b.nil? }
  goal = target.map { "#{_1 == :inside ? '' : '¬'}P (blockFetch xs i normal escaped breaks)" }.join(" ∨ ")
  puts <<~LEAN
    theorem block_#{k} {V : Type} (P : V → Prop) (xs : List V) (i : Int)
        (normal escaped : Int → V) (breaks : Int → Bool) :
        #{(guards + [goal]).join(" → ")} := by
      have h := block_cases xs i normal escaped breaks
      grind
    #print axioms block_#{k}
  LEAN
end
