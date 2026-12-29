# frozen_string_literal: true

# A Shop row has a type bit and a list of [partner type, passes where] pairs.
def observe_join(rows)
  joined = rows.flat_map { |left, partners| partners.map { |right, keep| [left, right, keep] } }
  retained = joined.select(&:last)
  [joined.map { |a, b, c| (a ? 4 : 0) + (b ? 2 : 0) + (c ? 1 : 0) }.uniq,
   retained.all?(&:first), retained.size]
end

bits = [false, true]
partners = bits.product(bits)
train = bits.product([[]] + partners.map { [_1] }).map { observe_join([_1]) }
# Forbid any subset of the eight cells, without choosing a projection in advance.
fits = (0...256).select do |mask|
  train.all? { |cells, safe, _| cells.none? { |i| mask[i] == 1 } == safe }
end
raise unless fits.one?
mask = fits.first
held = bits.product((0..2).flat_map { |n| partners.repeated_permutation(n).to_a }).repeated_permutation(2)
stats = Hash.new(0)
held.each do |rows|
  cells, safe, size = observe_join(rows)
  raise unless cells.none? { |i| mask[i] == 1 } == safe
  stats[size <=> rows.size] += 1
  stats[:rescued] += 1 if safe && !rows.all?(&:first)
end
warn "mask=#{mask} train=#{train.size} held=#{held.size} #{stats}"
raise unless observe_join([[true, [[false, true], [false, true]]]])[1..] == [true, 2]
raise if observe_join([[false, [[true, true]]]])[1]

cells = (0...8).filter_map do |i|
  next if mask[i].zero?
  "(a = #{i[2] == 1} ∧ b = #{i[1] == 1} ∧ c = #{i[0] == 1})"
end
puts <<~LEAN
  def forbidden (a b c : Bool) : Prop := #{cells.join(" ∨ ")}
  variable {A B : Type}
  def projectRows (xs : List A) (partners : A → List B) (keep : A → B → Bool) :=
    xs.flatMap (fun x => ((partners x).filter (keep x)).map (fun _ => x))

  theorem exactRows (xs : List A) (partners : A → List B) (keep : A → B → Bool)
      (left : A → Bool) (right : B → Bool) :
      (∀ x ∈ projectRows xs partners keep, left x = true) ↔
      (∀ x ∈ xs, ∀ y ∈ partners x, ¬ forbidden (left x) (right y) (keep x y)) := by
    have cell : ∀ a b c, ¬ forbidden a b c ↔ (c = true → a = true) := by
      intro a b c; cases a <;> cases b <;> cases c <;> simp [forbidden]
    simp only [projectRows, List.mem_flatMap, List.mem_map, List.mem_filter, cell]
    grind
  #print axioms exactRows
LEAN
puts <<~LEAN
  theorem preserveBase (xs : List A) (partners : A → List B) (keep : A → B → Bool)
      (left : A → Bool) (typed : ∀ x ∈ xs, left x = true) :
      ∀ x ∈ projectRows xs partners keep, left x = true := by
    apply (exactRows xs partners keep left (fun _ => false)).mpr
    intro x hx y _
    simp [forbidden, typed x hx]
  #print axioms preserveBase
LEAN
