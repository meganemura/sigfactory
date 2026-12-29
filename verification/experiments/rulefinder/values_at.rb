# frozen_string_literal: true

require_relative "query_space"

values = [nil, false, :tea]
lists = (0..3).flat_map { |n| values.repeated_permutation(n).to_a }
indices = (0..2).flat_map { |n| (-4..4).to_a.repeated_permutation(n).to_a }
predicates = [->(x) { x == :tea }, ->(x) { x != false }]
rows = []
lists.product(indices, predicates).each do |xs, js, accepts|
  hits = js.map { |i| (-xs.size...xs.size).cover?(i) }
  features = [xs.all?(&accepts), hits.all?, hits.any?, accepts.call(nil)]
  rows << [features, xs.values_at(*js).all?(&accepts) ? :safe : :unsafe]
end
rules = QuerySpace.infer(rows.uniq)
warn "#{rows.size} observations, #{rows.uniq.size} rows, #{rules.size} guards"
rules.each { |g, t| warn "#{g} => #{t}" }

puts File.read(File.join(__dir__, "NullableModel.txt"))
puts <<~LEAN
  def valid {V : Type} (xs : List V) (i : Int) : Prop :=
    -(xs.length : Int) ≤ i ∧ i < xs.length

  def many {V : Type} (xs : List (Option V)) (js : List Int) :=
    js.map fun i => (slot xs i).join

  theorem many_cases {V : Type} (xs : List (Option V)) (js : List Int)
      (P : Option V → Prop) :
      ((∀ i ∈ js, valid xs i) ∨ ((∀ y ∈ many xs js, P y) → P none)) ∧
      ((∀ i ∈ js, (valid xs i → ∀ x ∈ xs, P x) ∧ (¬valid xs i → P none)) →
        ∀ y ∈ many xs js, P y) := by
    constructor
    · by_cases all : ∀ i ∈ js, valid xs i
      · exact .inl all
      · right
        intro safe
        apply Classical.byContradiction
        intro bad
        apply all
        intro i hi
        have mem : (slot xs i).join ∈ many xs js := List.mem_map.mpr ⟨i, hi, rfl⟩
        rcases observations xs i with ⟨_, e, _⟩ | ⟨_, _, lo, up⟩
        · rw [e] at mem
          exact False.elim (bad (safe none mem))
        · exact ⟨lo, up⟩
    · intro h y hy
      obtain ⟨i, hi, rfl⟩ := List.mem_map.mp hy
      rcases observations xs i with ⟨_, e, out⟩ | ⟨_, mem, lo, up⟩
      · rw [e]
        exact (h i hi).2 (by unfold valid; omega)
      · exact (h i hi).1 ⟨lo, up⟩ _ mem
LEAN

facts = ["∀ x ∈ xs, P x", "∀ i ∈ js, valid xs i", "∃ i ∈ js, valid xs i", "P none"]
rules.each_with_index do |(cube, target), k|
  guards = facts.zip(cube).filter_map { |f, b| "(#{b ? '' : '¬'}(#{f}))" unless b.nil? }
  goal = target.map { "#{_1 == :safe ? '' : '¬'}(∀ y ∈ many xs js, P y)" }.join(" ∨ ")
  puts <<~LEAN
    theorem many_#{k} {V : Type} (xs : List (Option V)) (js : List Int)
        (P : Option V → Prop) :
        #{(guards + [goal]).join(" → ")} := by
      have h := many_cases xs js P
      grind
    #print axioms many_#{k}
  LEAN
end

guard_id = rules.to_a.index { |(g, t)| t == [:safe] && g[1].nil? && g[2].nil? }
raise unless guard_id
puts <<~LEAN
  theorem filtered_many {V : Type} (source : List (Option V)) (keep : Option V → Bool)
      (js : List Int) (P : Option V → Prop) (typed : ∀ x ∈ source, P x) (nullable : P none) :
      ∀ y ∈ many (source.filter keep) js, P y := by
    apply many_#{guard_id}
    · intro x hx
      exact typed x (List.mem_filter.mp hx).1
    · exact nullable
  #print axioms filtered_many
LEAN
