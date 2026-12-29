# frozen_string_literal: true

require_relative "query_space"

values = [nil, false, :tea]
lists = (0..3).flat_map { |n| values.repeated_permutation(n).to_a }
calls = lists.product((-4..4).to_a, values)
predicates = {
  present: ->(v) { !v.nil? },
  product: ->(v) { v == :tea },
  boolean: ->(v) { v == false }
}
reference = nil
predicates.each do |name, accepts|
  rows = calls.map do |xs, i, default|
    facts = [xs.all?(&accepts), accepts.call(default), i < -xs.size, i < xs.size]
    [facts, accepts.call(xs.fetch(i, default)) ? :inside : :outside]
  end
  rules = QuerySpace.infer(rows.uniq)
  warn "#{name} #{rows.size} calls, #{rows.uniq.size} rows, #{rules.size} guards"
  reference ||= rules
  raise unless rules == reference
end
warn "wrong || fallback: #{calls.count { |xs, i, d| (xs[i] || d) != xs.fetch(i, d) }}"
puts File.read(File.join(__dir__, "NullableModel.txt"))
puts <<~LEAN
  def fetch {V : Type} (xs : List V) (i : Int) (fallback : V) : V :=
    (slot xs i).getD fallback

  theorem fetch_cases {V : Type} (xs : List V) (i : Int) (fallback : V) :
      ((i < -(xs.length : Int) ∨ i ≥ xs.length) ∧ fetch xs i fallback = fallback) ∨
      (-(xs.length : Int) ≤ i ∧ i < xs.length ∧ fetch xs i fallback ∈ xs) := by
    unfold fetch
    rcases slot_spec xs i with ⟨h, out⟩ | ⟨lo, hi, x, mem, h⟩
    · rw [h]
      exact .inl ⟨out, rfl⟩
    · rw [h]
      exact .inr ⟨lo, hi, mem⟩
LEAN
facts = ["∀ x ∈ xs, P x", "P fallback", "i < -(xs.length : Int)", "i < (xs.length : Int)"]
reference.each_with_index do |(cube, target), k|
  warn "#{cube} => #{target}"
  guards = facts.zip(cube).filter_map { |f, b| "(#{b ? '' : '¬'}(#{f}))" unless b.nil? }
  goal = target.map { "#{_1 == :inside ? '' : '¬'}P (fetch xs i fallback)" }.join(" ∨ ")
  puts <<~LEAN
    theorem fetch_#{k} {V : Type} (P : V → Prop) (xs : List V) (i : Int) (fallback : V) :
        #{(guards + [goal]).join(" → ")} := by
      have h := fetch_cases xs i fallback
      grind
    #print axioms fetch_#{k}
  LEAN
end

unconditional = reference.to_a.index { |cube, target| cube.drop(2).all?(&:nil?) && target == [:inside] }
raise unless unconditional
puts <<~LEAN
  theorem filtered_fetch {V : Type} (P : V → Prop) (source : List V)
      (keep : V → Bool) (i : Int) (fallback : V)
      (typed : ∀ x ∈ source, P x) (safe : P fallback) :
      P (fetch (source.filter keep) i fallback) := by
    apply fetch_#{unconditional}
    · intro x hx
      exact typed x (List.mem_filter.mp hx).1
    · exact safe

  #print axioms filtered_fetch
LEAN
