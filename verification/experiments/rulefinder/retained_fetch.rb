# frozen_string_literal: true

values = [nil, false, 0, :tea]
train = (0..3).flat_map { |n| values.repeated_permutation(n).to_a }
moves = %i[current same previous next fallback]
actions = values.product([true, false]).to_h { |key| [key, moves] }
train.reject(&:empty?).each do |xs|
  x, *rest = xs
  tail = rest.filter_map(&:itself)
  (0..3).each do |k|
    answer = xs.filter_map(&:itself).fetch(k, :missing)
    options = { current: x, same: tail.fetch(k, :missing), previous: k > 0 ? tail.fetch(k - 1, :missing) : :invalid,
                next: tail.fetch(k + 1, :missing), fallback: :missing }
    key = [x, k.zero?]
    actions[key] = actions.fetch(key).select { |action| options.fetch(action) == answer }
  end
end
raise unless actions.values.all?(&:one?)
actions.transform_values!(&:first)
[true, false].each { |z| raise unless actions[[0, z]] == actions[[:tea, z]] }
fits = (-2..2).to_a.repeated_permutation(2).select do |a, b|
  train.all? do |xs|
    (-4..-1).all? do |i|
      j = a * i + b
      j >= 0 && xs.filter_map(&:itself).fetch(i, :missing) == xs.reverse.filter_map(&:itself).fetch(j, :missing)
    end
  end
end
raise unless fits.one?
warn "#{actions.inspect} negative=#{fits.inspect}"
a, b = fits.first
counts = Hash.new(0)
values.repeated_permutation(5) do |xs|
  (-6..6).each do |i|
    k = i < 0 ? a * i + b : i
    answer = (i < 0 ? xs.reverse : xs).each do |x|
      case actions.fetch([x, k.zero?])
      when :current then break x
      when :same then next
      when :previous then k -= 1
      else raise
      end
    end
    answer = :missing if answer.is_a?(Array)
    actual = xs.filter_map(&:itself).fetch(i, :missing)
    raise unless answer == actual
    counts[:total] += 1
    counts[:wrong] += 1 if xs.fetch(i, :missing) != actual
    counts[:fallback] += 1 if actual == :missing
  end
end
warn counts.inspect

%w[NullableModel.txt FilterModel.txt].each { |f| puts File.read(File.join(__dir__, f)) }
puts <<~LEAN
  variable {V : Type}
  def scan : List (Value V) → Nat → Option (Value V)
    | [], _ => none
LEAN
{nil => ".nilVal", false => ".falseVal", 0 => ".other x"}.each do |v, pattern|
  [true, false].each do |zero|
    index = zero ? "0" : "(k + 1)"
    body = { current: "some (#{pattern})", same: "scan xs #{index}", previous: "scan xs k" }
    action = actions.fetch([v, zero])
    pat = action == :current ? pattern : pattern.sub(" x", " _")
    tail = action == :current ? "_" : "xs"
    puts "  | (#{pat}) :: #{tail}, #{index} => #{body.fetch(action)}"
  end
end
puts <<~LEAN
  theorem scan_eq (xs : List (Value V)) (k : Nat) :
      scan xs k = (xs.filterMap truth)[k]? := by
    induction xs generalizing k with
    | nil => rfl
    | cons x xs ih =>
      cases x <;> cases k <;> simp [scan, List.filterMap_cons, truth, ih]

  def signedScan (xs : List (Value V)) (i : Int) :=
    if i < 0 then scan xs.reverse ((#{a}) * i + (#{b})).toNat else scan xs i.toNat

  theorem signed_eq (xs : List (Value V)) (i : Int) :
      signedScan xs i = slot (xs.filterMap truth) i := by
    unfold signedScan slot
    by_cases neg : i < 0
    · simp only [neg, ite_true, scan_eq, List.filterMap_reverse]
      generalize xs.filterMap truth = ys
      by_cases valid : (-1 * i + -1).toNat < ys.length
      · rw [List.getElem?_reverse valid]
        simp only [ite_eq_right (show ¬i + (ys.length : Int) < 0 by omega)]
        congr 1
        omega
      · rw [List.getElem?_eq_none (by rw [List.length_reverse]; omega)]
        simp [show i + (ys.length : Int) < 0 by omega]
    · simp [neg, scan_eq]

  theorem fetch_type (xs : List (Value V)) (i : Int) (d : Value V) (P : Value V → Prop) :
      P ((slot (xs.filterMap truth) i).getD d) ↔
      match signedScan xs i with
      | none => P d
      | some v => P v := by
    rw [signed_eq]
    cases slot (xs.filterMap truth) i <;> rfl

  #print axioms fetch_type
LEAN

puts <<~LEAN
  theorem no_false (xs : List (Value V)) (i : Int) (d : Value V) :
      (slot (xs.filterMap truth) i).getD d = .falseVal ↔
        signedScan xs i = none ∧ d = .falseVal := by
    rw [signed_eq]
    rcases slot_spec (xs.filterMap truth) i with ⟨h, _⟩ | ⟨_, _, x, hx, h⟩
    · simp [h]
    · obtain ⟨v, _, e⟩ := List.mem_filterMap.mp hx
      cases v <;> simp [truth] at e
      subst x
      simp [h]

  #print axioms no_false
LEAN
