# frozen_string_literal: true

require_relative "event_cut"
require_relative "varying_race"

puts <<~LEAN
  structure Events where
    xs : List Bool
    i : Nat
    j : Nat
    hi : i ≤ xs.length
    hj : j ≤ xs.length

  def tag : Sum Bool Bool → Outcome
    | .inl _ => .normal
    | .inr true => .a
    | .inr false => .b

  def execute (op : Op) (e : Events) :=
    tag (run (decide (e.i ≤ e.j)) op false (e.xs.take (min e.i e.j)))
LEAN

EVENT_RULES.each do |op, (v, skip, _)|
  puts <<~LEAN
    def encode_#{op} (e : Events) : World := ⟨e.i, e.j, gap #{v} #{skip} e.xs⟩
    theorem bridge_#{op} (e : Events) :
        execute .#{op} e = race (encode_#{op} e).k e.i e.j := by
      unfold execute
      rw [event_#{op} _ _ _ _ (by have := e.hi; omega)]
      simp [encode_#{op}, race]
      split <;> split <;> simp_all [tag] <;> grind
  LEAN
  %w[a b normal].each do |y|
    puts <<~LEAN
      theorem events_#{op}_#{y} (es : List Events) :
          (∃ e ∈ es, execute .#{op} e = .#{y}) ↔
          choose_#{y} (es.map encode_#{op}) = some .#{y} := by
        rw [← selected_#{y}]
        constructor
        · rintro ⟨e, he, h⟩
          rw [bridge_#{op}] at h
          exact ⟨encode_#{op} e, List.mem_map.mpr ⟨e, he, rfl⟩, h⟩
        · rintro ⟨w, hw, h⟩
          obtain ⟨e, he, rfl⟩ := List.mem_map.mp hw
          exact ⟨e, he, by rw [bridge_#{op}]; exact h⟩
      #print axioms events_#{op}_#{y}
    LEAN
  end
end

EVENT_RULES.each do |op, (v, skip, normal)|
  checked = 0
  [nil, false, 0, ""].repeated_permutation(4) do |xs|
    pos = xs.each_index.select { |j| !!xs[j] == v }[skip]
    k = (pos || xs.length) + 1
    grid(xs.length).each do |i, j|
      actual = xs.dup.insert(j, :b).insert(i + (i > j ? 1 : 0), :a)
                 .public_send("#{op}?") { |x| break x if Symbol === x; x }
      predicted = [i, j].min < k ? (i <= j ? :a : :b) : normal
      raise unless predicted == actual
      checked += 1
    end
  end
  warn "#{op} derived cutoffs #{checked}"
end
