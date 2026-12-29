# frozen_string_literal: true

# A normal prefix followed by the first break. Sum.inl records ordinary completion.
puts <<~LEAN
  inductive Op where | any | none | all | one

  def run {A : Type} (z : A) (op : Op) (seen : Bool) : List Bool → Sum Bool A
    | [] => .inr z
    | x :: xs =>
      match op with
      | .any => if x then .inl true else run z .any seen xs
      | .none => if x then .inl false else run z .none seen xs
      | .all => if x then run z .all seen xs else .inl false
      | .one => if x && seen then .inl false else run z .one (x || seen) xs
LEAN

def observe(m, xs, tail)
  (xs + [:stop] + tail).public_send(m) do |v|
    break :hit if v == :stop
    raise if v == :poison
    v
  end == :hit
end

%i[any? none? all? one?].each do |m|
  rows = (0..6).flat_map { |n| [false, true].repeated_permutation(n).to_a }.map do |xs|
    [xs, observe(m, xs, [])]
  end
  fits = [false, true].product([1, 2, 3]).select do |v, k|
    rows.all? { |xs, y| (xs.count(v) < k) == y }
  end
  raise unless fits.one?
  v, k = fits.first
  held = [nil, false, 0, ""].repeated_permutation(7)
  hits = held.count do |xs|
    y = observe(m, xs, [:poison])
    raise unless y == (xs.count { |x| !!x == v } < k)
    y
  end
  warn "#{m} #{fits.inspect} #{rows.count(&:last)}/#{rows.size} #{hits}/#{held.size}"
  op = m.to_s.delete_suffix("?")
  extra = op == "one" ? " + (if seen then 1 else 0)" : ""
  puts <<~LEAN
    theorem reaches_#{op} {A : Type} (z : A) (seen : Bool) (xs : List Bool) :
        run z .#{op} seen xs = .inr z ↔ xs.count #{v}#{extra} < #{k} := by
      induction xs generalizing seen with
      | nil => cases seen <;> simp [run]
      | cons x xs ih =>
        cases x <;> cases seen <;> simp [run, ih] <;> omega
    #print axioms reaches_#{op}
  LEAN
end
