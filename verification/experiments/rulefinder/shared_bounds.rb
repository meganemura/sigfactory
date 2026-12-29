# frozen_string_literal: true

# One entry per stable flag. Each site emits on its false and/or true branch.
sites = [false, true].repeated_permutation(2).to_a

def outputs(groups)
  [0, 1].repeated_permutation(groups.size).map do |world|
    groups.each_with_index.flat_map { |g, j| g.filter_map { |branches| branches[world[j]] } }
  end
end

ops = {
  left: ->(x, _) { x }, right: ->(_, y) { y },
  min: ->(x, y) { [x, y].min }, max: ->(x, y) { [x, y].max },
  sum: ->(x, y) { x + y }, diff: ->(x, y) { (x - y).abs }
}
train = (1..2).flat_map { |n| sites.repeated_permutation(n).to_a }
training = train.product(train).map do |groups|
  [groups.map { |g| g.transpose.map { _1.count(true) } }, outputs(groups).map(&:length).minmax]
end
fits = [0, 1].map do |side|
  ops.keys.product(ops.keys).select do |local, combine|
    training.all? do |groups, sizes|
      groups.map { |pair| ops[local].call(*pair) }.reduce(0, &ops[combine]) == sizes[side]
    end
  end
end
warn "#{training.size} training #{fits.inspect}"
raise unless fits.all?(&:one?)
stats = Hash.new(0)
sites.repeated_permutation(6) do |rows|
  groups = rows.each_slice(2).to_a
  lists = outputs(groups)
  lo, hi = fits.map do |pair|
    local, combine = pair.first
    groups.map { |g| ops[local].call(*g.transpose.map { _1.count(true) }) }.reduce(0, &ops[combine])
  end
  raise unless [lo, hi] == lists.map(&:length).minmax
  independent_lo = rows.count(&:all?)
  independent_hi = rows.count(&:any?)
  (-7..7).each do |i|
    hits = lists.map { |xs| xs.fetch(i, :missing) != :missing }
    raise unless hits.all? == (-lo...lo).cover?(i) && hits.any? == (-hi...hi).cover?(i)
    stats[:total] += 1
    if hits.all?
      stats[:hit] += 1
      stats[:new_hit] += 1 unless (-independent_lo...independent_lo).cover?(i)
    elsif hits.none?
      stats[:miss] += 1
      stats[:new_miss] += 1 if (-independent_hi...independent_hi).cover?(i)
    end
  end
end
warn stats.inspect

lean = { min: "min", max: "max", sum: "(· + ·)" }
%w[lower upper].zip(fits).each do |name, pair|
  local, combine = pair.first
  puts <<~LEAN
    def #{name} : List (Nat × Nat) → Nat
      | [] => 0
      | (a,b) :: rest => #{lean.fetch(combine)} (#{lean.fetch(local)} a b) (#{name} rest)
  LEAN
end
puts DATA.read
__END__

def possible : List (Nat × Nat) → Nat → Prop
  | [], n => n = 0
  | (a,b) :: rest, n => ∃ m, possible rest m ∧ (n = a + m ∨ n = b + m)

theorem extrema (gs : List (Nat × Nat)) :
    possible gs (lower gs) ∧ possible gs (upper gs) ∧
    ∀ n, possible gs n → lower gs ≤ n ∧ n ≤ upper gs := by
  induction gs with
  | nil => simp [possible, lower, upper]
  | cons g gs ih =>
    obtain ⟨lo, hi, bounds⟩ := ih
    obtain ⟨a,b⟩ := g
    simp only [lower, upper, possible]
    refine ⟨⟨lower gs, lo, by omega⟩, ⟨upper gs, hi, by omega⟩, ?_⟩
    rintro n ⟨m, hm, e⟩
    have := bounds m hm
    omega

def hit (n : Nat) (i : Int) := -(n : Int) ≤ i ∧ i < n

theorem signed_summary (gs : List (Nat × Nat)) (i : Int) :
    ((∀ n, possible gs n → hit n i) ↔ hit (lower gs) i) ∧
    ((∃ n, possible gs n ∧ hit n i) ↔ hit (upper gs) i) := by
  obtain ⟨lo, hi, bounds⟩ := extrema gs
  unfold hit
  refine ⟨⟨fun h => h _ lo, ?_⟩, ⟨?_, fun h => ⟨_, hi, h⟩⟩⟩
  · intro h n hn
    have := bounds n hn
    omega
  · rintro ⟨n, hn, h⟩
    have := bounds n hn
    omega

#print axioms signed_summary
