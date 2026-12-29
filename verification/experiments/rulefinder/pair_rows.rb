# frozen_string_literal: true

# Distinguish row identity without using the output membership predicate.
probes = (0..2).flat_map do |n|
  xs = Array.new(n) { |r| [r, r] }
  (-5..5).map { |i| [xs, i, xs.flat_map(&:itself)[i]] }
end
candidates = (-2..2).to_a.product((1..4).to_a, (-2..2).to_a)
fits = candidates.select do |shift, stride, bias|
  probes.all? { |xs, i, row| xs[(i + shift).div(stride) + bias]&.first == row }
end
warn "#{probes.size} probes, #{candidates.size} candidates, #{fits.inspect}"
shift, stride, bias = fits.min_by { |a, _, c| a.abs + c.abs }
raise unless shift
raise unless fits.all? { |a, b, c| b == 2 && a + 2 * c == 0 }

# All four abstractions check exactly the same requests and nil policy.
counts = Hash.new(0)
mixed = 0
requests = (-7..7).to_a.repeated_permutation(3).to_a
[true, false].repeated_permutation(6) do |bits|
  pairs = bits.each_slice(2).to_a
  columns = pairs.transpose
  requests.each do |js|
    actual = bits.values_at(*js)
    positions = js.map { |i| [(i + shift).div(stride) + bias, i % 2] }
    results = positions.map { |r, col| pairs[r]&.fetch(col) }
    raise unless results == actual
    [false, true].each do |nullable|
      next if !nullable && actual.include?(nil)

      used = positions.select { |r, _| pairs[r] }
      by_column = used.all? { |_, c| columns[c].all? }
      by_row = used.all? { |r, _| pairs[r].all? }
      by_cell = used.all? { |r, c| pairs[r][c] }
      raise unless by_cell == actual.compact.all?
      next unless by_cell
      mixed += 1 if used.all? { |r, c| pairs[r].all? || columns[c].all? }

      counts[[by_column, by_row]] += 1
    end
  end
end
warn "safe by [column,row] #{counts.inspect}"
warn "per-request row or column #{mixed}"

puts File.read(File.join(__dir__, "NullableModel.txt"))
puts File.read(File.join(__dir__, "PairModel.txt"))
puts <<~LEAN
  def rowIndex (i : Int) : Int := (i + (#{shift})) / #{stride} + (#{bias})

  def field {V : Type} (i : Int) (p : V × V) : V :=
    if i % 2 = 0 then p.1 else p.2

  theorem nat_cell {V : Type} (xs : List (V × V)) (j : Nat) :
      (expand xs)[j]? = xs[j / 2]?.map (field j) := by
    induction xs generalizing j with
    | nil => simp [expand]
    | cons p xs ih =>
      change (p.1 :: p.2 :: expand xs)[j]? = _
      cases j with
      | zero => rfl
      | succ j =>
        cases j with
        | zero => rfl
        | succ j =>
          have eq : @field V (j.succ.succ : Int) = field j := by
            funext p
            unfold field
            rw [show (j.succ.succ : Int) % 2 = (j : Int) % 2 by omega]
          rw [eq, show j.succ.succ / 2 = (j / 2).succ by omega]
          exact ih j

  theorem signed_cell {V : Type} (xs : List (V × V)) (i : Int) :
      slot (expand xs) i = (slot xs (rowIndex i)).map (field i) := by
    simp only [slot, length_expand, rowIndex, Int.add_zero]
    generalize he : (if i < 0 then i + ((2 * xs.length : Nat) : Int) else i) = j
    generalize hr : (if i / 2 < 0 then i / 2 + (xs.length : Int) else i / 2) = r
    have rel : j / 2 = r ∧ j % 2 = i % 2 := by
      split at he <;> split at hr <;> omega
    by_cases neg : j < 0
    · simp [neg, show r < 0 by omega]
    · have eq : @field V (j.toNat : Int) = field i := by
        funext p
        unfold field
        rw [show (j.toNat : Int) % 2 = i % 2 by omega]
      simp only [ite_eq_right neg, ite_eq_right (show ¬r < 0 by omega), nat_cell, eq,
        show j.toNat / 2 = r.toNat by omega]

  #print axioms signed_cell
LEAN

puts <<~LEAN
  theorem exact_cells {V : Type} (xs : List (Option V × Option V))
      (js : List Int) (P : Option V → Prop) :
      (∀ v ∈ js.map (fun i => (slot (expand xs) i).join), P v) ↔
      ∀ i ∈ js, (slot xs (rowIndex i) = none → P none) ∧
        (∀ p, slot xs (rowIndex i) = some p → P (field i p)) := by
    simp only [List.forall_mem_map, signed_cell]
    apply forall_congr'
    intro i
    apply forall_congr'
    intro _
    cases slot xs (rowIndex i) <;> simp

  #print axioms exact_cells
LEAN
