# frozen_string_literal: true

# Insert B first so that A precedes B in the same gap.
def race(xs, m, i, j)
  events = xs.dup.insert(j, :b).insert(i + (i > j ? 1 : 0), :a)
  result = events.public_send(m) { |x| break x if Symbol === x; x }
  Symbol === result ? result : :normal
end

def races(xs, m)
  gaps = (0..xs.size).to_a
  intervals = gaps.combination(2).to_a + gaps.map { [_1, _1] }
  table = gaps.map { |i| gaps.map { |j| race(xs, m, i, j) } }
  alone = gaps.map { |i| xs.dup.insert(i, :a).public_send(m) { |x| break x if x == :a; x } == :a }
  intervals.product(intervals).each do |(a, b), (c, d)|
    labels = (a..b).flat_map { |i| table[i][c..d] }.uniq
    yield [table[a][c], table[a][d], table[b][c], table[b][d]], labels, [alone[a], alone[c]]
  end
end

methods = %i[any? none? all? one?]
fits = %i[a b normal].to_h { [_1, (0..3).to_a] }
train = 0
methods.each do |m|
  (0..3).each do |n|
    [false, true].repeated_permutation(n) do |xs|
      races(xs, m) do |corners, labels, _|
        train += 1
        fits.each { |y, ids| ids.select! { |i| (corners[i] == y) == labels.include?(y) } }
      end
    end
  end
end
warn "#{train} #{fits}"
raise unless fits.values.all?(&:one?)
methods.each do |m|
  extra = [0, 0]
  total = 0
  [nil, false, 0, ""].repeated_permutation(4) do |xs|
    races(xs, m) do |corners, labels, alone|
      total += 1
      fits.each { |y, ids| raise unless (corners[ids.first] == y) == labels.include?(y) }
      %i[a b].each_with_index { |y, i| extra[i] += 1 if alone[i] && !labels.include?(y) }
    end
  end
  warn "#{m} #{total} excess #{extra}"
end

puts <<~LEAN
  inductive Outcome where | a | b | normal
  def race (cut i j : Nat) : Outcome :=
    if i ≤ j then (if i < cut then .a else .normal)
    else (if j < cut then .b else .normal)
LEAN
fits.each do |y, ids|
  u, v = %w[ac ad bc bd].fetch(ids.first).chars
  puts <<~LEAN
    theorem possible_#{y} (cut a b c d : Nat) (ha : a ≤ b) (hc : c ≤ d) :
        (∃ i j, a ≤ i ∧ i ≤ b ∧ c ≤ j ∧ j ≤ d ∧ race cut i j = .#{y}) ↔
        race cut #{u} #{v} = .#{y} := by
      constructor
      · rintro ⟨i, j, h₁, h₂, h₃, h₄, h⟩
        unfold race at *
        grind
      · intro h
        exact ⟨#{u}, #{v}, by omega, by omega, by omega, by omega, h⟩
    #print axioms possible_#{y}
  LEAN
end
