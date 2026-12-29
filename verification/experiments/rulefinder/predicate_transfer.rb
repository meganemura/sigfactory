# frozen_string_literal: true

def panel(values, lengths, method)
  lists = lengths.flat_map { |n| values.repeated_permutation(n).to_a }
  [true, false].repeated_permutation(values.size).map do |bits|
    pred = values.zip(bits).to_h.method(:fetch)
    same = lists.all? do |xs|
      xs.map(&:itself).public_send(method, &pred) == xs.filter_map(&:itself).public_send(method, &pred)
    end
    [bits, same]
  end
end

def fits?(cube, rows)
  rows.all? do |bits, same|
    cube.each_with_index.all? { |v, i| v.nil? || v == bits[i] } == same
  end
end

%w[FilterModel PredicateModel].each { puts File.read(File.join(__dir__, "#{_1}.txt")) }
ops = { any: "ys.any p", none: "!(ys.any p)", all: "ys.all p", one: "(ys.filter p).length == 1" }
ops.each do |name, expr|
  method = "#{name}?"
  train = panel([nil, false, 0, :tea], 0..3, method)
  fits = [nil, true, false].repeated_permutation(4).select { fits?(_1, train) }
  warn "#{name} #{fits.inspect} positive=#{train.count(&:last)}"
  raise unless fits.one? && fits?(fits.first, panel([nil, false, 0, "", []], [5], method))
  guard = fits.first.each_with_index.filter_map do |v, i|
    "p .#{%w[nilVal falseVal].fetch(i)} = #{v}" unless v.nil?
  end.join(" ∧ ")
  conclusion = name == :one ? "(xs.filter p) = ((retained xs).filter p)" : "op_#{name} p xs = op_#{name} p (retained xs)"
  puts <<~LEAN
    def op_#{name} {V : Type} (p : Value V → Bool) (ys : List (Value V)) := #{expr}
    theorem transfer_#{name} {V : Type} (p : Value V → Bool) :
        (∀ xs, op_#{name} p xs = op_#{name} p (retained xs)) ↔ #{guard} := by
      constructor
      · intro h
        have hn := h [.nilVal]
        have hf := h [.falseVal]
        cases a : p .nilVal <;> cases b : p .falseVal <;>
          simp [op_#{name}, retained, truth, List.filterMap_cons, a, b] at hn hf ⊢
      · rintro ⟨hn, hf⟩ xs
        have aux : #{conclusion} := by
          induction xs with
          | nil => rfl
          | cons x xs ih =>
            cases x <;> simp [#{name == :one ? "List.filter_cons, List.filterMap_cons" : "op_#{name}"}, retained, truth, hn, hf] at ih ⊢ <;> rw [ih]
        #{name == :one ? "unfold op_one <;> rw [aux]" : "exact aux"}
    #print axioms transfer_#{name}
  LEAN
end
