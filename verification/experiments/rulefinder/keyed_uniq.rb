# frozen_string_literal: true

def keyed_rows(alphabet, lengths)
  lengths.flat_map do |n|
    alphabet.repeated_permutation(n).map do |events|
      keys = events.map(&:first).each
      ys = events.map(&:last).uniq { keys.next }
      groups = events.group_by(&:first).values.map { |g| g.map(&:last) }
      counts = %i[first last any? all?].flat_map do |op|
        values = groups.map { _1.public_send(op) }
        [values.size, values.count(&:itself), values.count { !_1 }]
      end
      [counts, %i[empty? any? none? all? one?].map { ys.public_send(_1) }]
    end
  end
end

def predicts(rule, counts)
  i, t = rule
  n = counts[i]
  [n.zero?, n.positive?, n == 1, n > 1][t]
end

train = keyed_rows([:a, :b].product([nil, 0]), 0..3)
held = keyed_rows([nil, 0, 0.0].product([false, ""]), [6])
grammar = (0...12).to_a.product((0..3).to_a)
puts <<~LEAN
  variable {K : Type} [DecidableEq K]
  def scan (seen : List K) : List (K × Bool) → List (K × Bool)
    | [] => []
    | (k, b) :: xs => if k ∈ seen then scan seen xs else (k, b) :: scan (k :: seen) xs

  def tally (p : Bool → Bool) (seen : List K) : List (K × Bool) → Nat
    | [] => 0
    | (k, b) :: xs => (if k ∉ seen && p b then 1 else 0) + tally p (k :: seen) xs

  theorem tally_eq (p : Bool → Bool) (xs : List (K × Bool)) (s t : List K)
      (h : ∀ k, k ∈ s ↔ k ∈ t) :
      tally p s xs = ((scan t xs).filter (fun x => p x.2)).length := by
    induction xs generalizing s t with
    | nil => rfl
    | cons x xs ih =>
      obtain ⟨k, b⟩ := x
      by_cases hk : k ∈ t
      · have he : ∀ a, a ∈ k :: s ↔ a ∈ t := by simp [h]; grind
        simp [scan, tally, h, hk, ih _ _ he]
      · have he : ∀ a, a ∈ k :: s ↔ a ∈ k :: t := by simp [h]
        cases hp : p b <;> simp [scan, tally, h, hk, ih _ _ he, hp, Nat.add_comm]
LEAN
%w[empty any none all one].each_with_index do |op, j|
  fits = grammar.select { |r| train.all? { |counts, labels| predicts(r, counts) == labels[j] } }
  raise unless fits.all? { |r| held.all? { |counts, labels| predicts(r, counts) == labels[j] } }
  i, t = fits.fetch(0)
  raise unless i < 3
  wrong = held.count { |counts, labels| predicts([i + 3, t], counts) != labels[j] }
  warn "#{op} #{train.size} #{held.size} #{fits} last_errors=#{wrong}"
  p = ["(fun _ => true)", "id", "Bool.not"][i]
  cmp = ["= 0", "≥ 1", "= 1", "> 1"][t]
  lhs = ["ys.isEmpty", "ys.any Prod.snd", "!(ys.any Prod.snd)", "ys.all Prod.snd",
         "(ys.filter Prod.snd).length == 1"][j]
  puts <<~LEAN
    theorem keyed_#{op} (xs : List (K × Bool)) :
        let ys := scan [] xs
        (#{lhs}) = true ↔ tally #{p} [] xs #{cmp} := by
      dsimp only
      rw [tally_eq _ _ [] [] (by simp)]
      generalize scan [] xs = ys
      induction ys with
      | nil => simp
      | cons a ys ih => cases ha : a.2 <;> simp_all <;> grind
    #print axioms keyed_#{op}
  LEAN
end
