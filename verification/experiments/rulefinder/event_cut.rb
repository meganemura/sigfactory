# frozen_string_literal: true

require_relative "predicate_break"

puts <<~LEAN
  def gap (v : Bool) (skip : Nat) : List Bool → Nat
    | [] => 1
    | x :: xs =>
      if x == v && skip == 0 then 1
      else gap v (if x == v then skip - 1 else skip) xs + 1
LEAN

EVENT_RULES = {}
%i[any? none? all? one?].each do |m|
  train = (0..4).flat_map { |n| [false, true].repeated_permutation(n).to_a }.flat_map do |xs|
    (0..xs.size).map do |i|
      result = xs.dup.insert(i, :stop).public_send(m) { |x| break :hit if x == :stop; x }
      [xs, i, result]
    end
  end
  predict = lambda do |xs, i, (v, skip, offset, missing, normal)|
    pos = xs.each_index.select { |j| !!xs[j] == v }[skip]
    cut = pos ? pos + offset : xs.size + missing
    i < cut ? :hit : normal
  end
  fits = [true, false].product([0, 1, 2], [0, 1, 2], [0, 1], [true, false]).select do |rule|
    train.all? { |xs, i, y| predict.call(xs, i, rule) == y }
  end
  raise unless fits.one?
  held = Hash.new(0)
  [nil, false, 0, ""].repeated_permutation(6) do |xs|
    (0..6).each do |i|
      y = xs.dup.insert(i, :stop).public_send(m) { |x| break :hit if x == :stop; x }
      raise unless predict.call(xs, i, fits.first) == y
      held[y] += 1
    end
  end
  warn "#{m} #{train.size} #{fits} #{held}"
  v, skip, offset, missing, normal = fits.first
  raise unless offset == 1 && missing == 1
  op = m.to_s.delete_suffix("?")
  EVENT_RULES[op] = [v, skip, normal]
  rank = op == "one" ? "(if seen then 0 else #{skip})" : skip
  puts <<~LEAN
    theorem event_#{op} {A : Type} (z : A) (seen : Bool) (xs : List Bool)
        (i : Nat) (h : i ≤ xs.length) :
        run z .#{op} seen (xs.take i) =
        if i < gap #{v} #{rank} xs then .inr z else .inl #{normal} := by
      induction xs generalizing i seen with
      | nil => simp_all [gap, run]
      | cons x xs ih =>
        cases i with
        | zero => cases x <;> cases seen <;> simp [run, gap]
        | succ i =>
          have hi : i ≤ xs.length := by simpa using h
          cases x <;> cases seen <;> simp [run, gap, ih _ i hi]
    #print axioms event_#{op}
  LEAN
end
