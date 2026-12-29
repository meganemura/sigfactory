# frozen_string_literal: true

require_relative "coupled_race"

# Measure cutoff by actual calls, including the distinction between stopping
# at the last normal event and exhausting the array.
def worlds(m, alphabet, n)
  alphabet.repeated_permutation(n).flat_map do |xs|
    k = (0..n).find do |i|
      xs.dup.insert(i, :stop).public_send(m) { |x| break :hit if x == :stop; x } != :hit
    end || n + 1
    grid(n).map { |i, j| [i, j, k, race(xs, m, i, j)] }
  end.uniq
end

def winners(set, rule)
  group, weight, direction = rule
  eligible = set.select { |i, j, *_| group == :all || (i <= j ? :le : :gt) == group }
  score = ->((i, j, k, _)) { [i, j].min + weight * k }
  best = eligible.map(&score).public_send(direction)
  eligible.select { score.call(_1) == best }
end

def exact?(set, rule, label)
  expected = set.any? { _1.last == label }
  selected = winners(set, rule)
  return !expected if selected.empty?
  selected.all? { (_1.last == label) == expected }
end

grammar = %i[all le gt].product((-2..2).to_a, %i[min max])
fits = %i[a b normal].to_h { [_1, grammar.dup] }
train = worlds(:any?, [true, false], 3).combination(2)
train.each { |set| fits.each { |y, rules| rules.select! { exact?(set, _1, y) } } }
warn "#{train.size} #{fits}"
raise unless fits.values.all?(&:one?)
%i[any? none? all? one?].each do |m|
  held = worlds(m, [nil, 0], 3).combination(3)
  missed = Hash.new(0)
  held.each do |set|
    fits.each do |y, (rule)|
      raise unless exact?(set, rule, y)
      g, _, dir = rule
      missed[y] += 1 unless exact?(set, [g, 0, dir], y)
    end
  end
  warn "#{m} #{held.size} absolute failures #{missed}"
end

fits.each do |y, ((group, w, dir))|
  guard = { all: "True", le: "i ≤ j", gt: "i > j" }.fetch(group)
  raise unless w == -1
  cmp = dir == :min ? "≤" : "≥"
  puts <<~LEAN
    theorem varying_#{y} (S T : Nat → Nat → Nat → Prop)
        (valid : ∀ i j k, T i j k → S i j k)
        (cover : ∀ i j k, S i j k → #{guard} →
          ∃ u v z, T u v z ∧ #{guard.tr("ij", "uv")} ∧ min u v + k #{cmp} min i j + z) :
        (∃ i j k, S i j k ∧ race k i j = .#{y}) ↔
        (∃ i j k, T i j k ∧ race k i j = .#{y}) := by
      constructor
      · rintro ⟨i, j, k, h, e⟩
        unfold race at e
        have hg : #{guard} := by grind
        obtain ⟨u, v, z, ht, ho, hs⟩ := cover i j k h hg
        exact ⟨u, v, z, ht, by unfold race; grind⟩
      · rintro ⟨i, j, k, ht, e⟩
        exact ⟨i, j, k, valid i j k ht, e⟩
    #print axioms varying_#{y}
  LEAN
end

puts File.read(File.join(__dir__, "PickRace.txt"))
fits.each do |y, ((group, _, dir))|
  guard = { all: "true", le: "decide (x.i ≤ x.j)", gt: "decide (x.i > x.j)" }.fetch(group)
  score = dir == :min ? "delta" : "(fun x => -delta x)"
  puts <<~LEAN
    def choose_#{y} (xs : List World) :=
        (pick #{score} (xs.filter (fun #{group == :all ? "_" : "x"} => #{guard}))).map
          (fun z => race z.k z.i z.j)
    theorem selected_#{y} (xs : List World) :
        (∃ x ∈ xs, race x.k x.i x.j = .#{y}) ↔ choose_#{y} xs = some .#{y} := by
      unfold choose_#{y}
      apply witness
      · intro x h
        unfold race at h
        grind
      · intro x z hg hf he
        unfold delta at hf
        unfold race at *
        grind
    #print axioms selected_#{y}
  LEAN
end

pool = worlds(:any?, [0, nil], 1)
(0..4).each do |n|
  lists = pool.repeated_permutation(n)
  lists.each do |set|
    fits.each do |y, (rule)|
      pick = winners(set, rule).first
      raise unless (pick&.last == y) == set.any? { _1.last == y }
    end
  end
  warn "ordered length #{n}: #{lists.size}"
end
