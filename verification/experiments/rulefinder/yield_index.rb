# frozen_string_literal: true

# Piecewise affine argument maps, with a correction term for negative input.
candidates = (-2..2).to_a.repeated_permutation(4).to_a
def transform(coeffs, n, i)
  a, b, c, d = coeffs
  a * i + b * n + c + (i.negative? ? d * n : 0)
end

misses = (0..5).to_a.product((-7..7).to_a).filter_map do |n, i|
  xs = Array.new(n, :stock)
  value = xs.fetch(i) { |j| j }
  [n, i, value] unless value == :stock
end
train, test = misses.partition { |n, _, _| n <= 3 }
models = {}
{ sign: :negative?.to_proc, boundary: ->(x) { x == -1 }, exact: ->(x) { x } }.each do |name, observe|
  fits = candidates.select do |coeffs|
    train.all? { |n, i, y| observe.call(transform(coeffs, n, i)) == observe.call(y) }
  end
  survivors = fits.select do |coeffs|
    test.all? { |n, i, y| observe.call(transform(coeffs, n, i)) == observe.call(y) }
  end
  models[name] = survivors
  warn "#{name}: #{train.size} training -> #{fits.size}, #{test.size} held out -> #{survivors.size}"
end
raise unless models[:exact].one?
a, b, c, d = models[:exact].first
warn "recovered #{[a, b, c, d]}"
alternative = [1, 0, 0, 1]
raise unless models[:sign].include?(alternative)
raise if models[:boundary].include?(alternative)
warn "boundary mismatch #{misses.count { |n, i, y| (transform(alternative, n, i) == -1) != (y == -1) }}"
puts File.read(File.join(__dir__, "NullableModel.txt"))
puts <<~LEAN
  def inferredArg (n i : Int) : Int :=
    (#{a}) * i + (#{b}) * n + (#{c}) + (if i < 0 then (#{d}) * n else 0)

  def shiftedArg (n i : Int) : Int := if i < 0 then i + n else i

  theorem arg_identity (n i : Int) : inferredArg n i = i := by
    simp [inferredArg]

  theorem sign_agreement (n : Nat) (i : Int)
      (miss : i < -(n : Int) ∨ i ≥ n) :
      (shiftedArg n i < 0 ↔ inferredArg n i < 0) := by
    rw [arg_identity]
    unfold shiftedArg
    split <;> omega

  theorem distinguish :
      shiftedArg 1 (-2) = -1 ∧ inferredArg 1 (-2) ≠ -1 := by decide

  #print axioms arg_identity
  #print axioms sign_agreement
  #print axioms distinguish
LEAN

puts <<~LEAN
  def chooseExit {V : Type} (xs : List V) (i : Int) (arg : Int → Int → Int)
      (normal escaped : V) : V :=
    (slot xs i).getD (if arg xs.length i < 0 then escaped else normal)

  theorem sign_transfer {V : Type} (xs : List V) (i : Int) (normal escaped : V) :
      chooseExit xs i inferredArg normal escaped =
        chooseExit xs i shiftedArg normal escaped := by
    unfold chooseExit
    rcases slot_spec xs i with ⟨_, out⟩ | ⟨_, _, x, _, h⟩
    · simp only [sign_agreement xs.length i out]
    · rw [h]
      rfl

  theorem negative_exit {V : Type} (xs : List V) (i : Int) (normal escaped : V)
      (below : i < -(xs.length : Int)) :
      chooseExit xs i inferredArg normal escaped = escaped := by
    unfold chooseExit
    rcases slot_spec xs i with ⟨h, _⟩ | ⟨lo, _⟩
    · simp [h, arg_identity, show i < 0 by omega]
    · omega

  #print axioms sign_transfer
  #print axioms negative_exit
LEAN
