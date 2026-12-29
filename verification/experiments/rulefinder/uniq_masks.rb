# frozen_string_literal: true

require_relative "compact_masks"

def match_uniq(xs, rule)
  mask, distinct, test = rule
  chosen = xs.select { mask[category(_1)] == 1 }
  n = (distinct ? chosen.uniq : chosen).size
  [n.zero?, n.positive?, n == 1, n > 1][test]
end

puts <<~LEAN
  theorem singleClass {A : Type} {ys : List A} (nd : ys.Nodup) :
      ys.length = 1 ↔ ∃ a, ∀ x, x ∈ ys ↔ x = a := by
    constructor
    · intro h
      obtain ⟨a, rfl⟩ := List.length_eq_one_iff.mp h
      exact ⟨a, by simp⟩
    · rintro ⟨a, h⟩
      have p : ys.Perm [a] := (List.perm_ext_iff_of_nodup nd (by simp)).mpr (by simpa using h)
      exact p.length_eq
LEAN

grammar = (0...8).to_a.product([false, true], (0..3).to_a)
train = (0..3).flat_map { |n| [nil, false, 0, 1].repeated_permutation(n).to_a }
%w[empty any none all one].each do |op|
  m = "#{op}?"
  rows = train.map { |xs| [xs, xs.uniq.public_send(m)] }
  fits = grammar.select { |r| rows.all? { |xs, y| match_uniq(xs, r) == y } }
  collision = rows.group_by { |xs, _| xs.map { category(_1) } }.values.find { |rs| rs.map(&:last).uniq.size > 1 }
  held = [nil, false, 0, 0.0, "", []].repeated_permutation(5)
  changed = held.count do |xs|
    y = xs.uniq.public_send(m)
    raise unless fits.all? { match_uniq(xs, _1) == y }
    y != xs.public_send(m)
  end
  warn "#{op} #{fits} #{collision&.first(2)} changed=#{changed}/#{held.size}"
  mask, distinct, test = fits.fetch(0)
  pred = { 7 => "True", 4 => "truthy x = true", 3 => "truthy x = false" }.fetch(mask)
  formula = case [distinct, test]
            when [false, 0] then "¬ ∃ x ∈ xs, #{pred}"
            when [false, 1] then "∃ x ∈ xs, #{pred}"
            when [true, 2] then "∃ a, ∀ x, (x ∈ xs ∧ #{pred}) ↔ x = a"
            else raise
            end
  proof = { "empty" => "List.isEmpty_iff, List.eq_nil_iff_forall_not_mem, same",
            "any" => "List.any_eq_true, same", "none" => "same", "all" => "List.all_eq_true, same",
            "one" => "singleClass (nd.sublist List.filter_sublist), same" }.fetch(op)
  proof = "simp [#{proof}] <;> grind"
  puts <<~LEAN
    theorem uniq_#{op} {V : Type} (xs ys : List (Value V))
        (same : ∀ x, x ∈ ys ↔ x ∈ xs) #{distinct ? '(nd : ys.Nodup)' : ''} :
        eval_#{op} ys = true ↔ #{formula} := by
      unfold eval_#{op}
      #{proof}
    #print axioms uniq_#{op}
  LEAN
end

puts <<~LEAN
  def erasePayload : Value Nat → Value Unit
    | .nilVal => .nilVal
    | .falseVal => .falseVal
    | .other _ => .other ()

  theorem uniq_needs_equality :
      ¬ ∃ f : List (Value Unit) → Bool, ∀ xs ys : List (Value Nat),
        (∀ x, x ∈ ys ↔ x ∈ xs) → ys.Nodup →
          f (xs.map erasePayload) = eval_one ys := by
    rintro ⟨f, h⟩
    have a := h [.other 0, .other 0] [.other 0] (by simp) (by simp)
    have b := h [.other 0, .other 1] [.other 0, .other 1] (by simp) (by simp)
    have bad := a.symm.trans b
    contradiction
  #print axioms uniq_needs_equality
LEAN
