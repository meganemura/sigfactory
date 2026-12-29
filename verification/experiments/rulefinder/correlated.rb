# frozen_string_literal: true

# Four block sites read alternating flags A, B, A, B. Use nil and false
# interchangeably for a skipped emission in the abstract trace.
symbols = [nil, 0, :tea]
predicates = [true, false].repeated_permutation(3).map { symbols.zip(_1).to_h }
flags = [0, 1].repeated_permutation(2).to_a
masks = (0..3).to_a
[:first, :last].each do |name|
  counts = Hash.new(0)
  symbols.repeated_permutation(8) do |bits|
    sites = bits.each_slice(2).to_a
    results = flags.map do |world|
      sites.each_with_index.filter_map { |options, j| options[world[j % 2]] }.public_send(name)
    end
    ordered = name == :first ? sites : sites.reverse
    projections = masks.map do |mask|
      flags.flat_map do |world|
        possible = []
        ordered.each_with_index do |options, j|
          flag = (name == :first ? j : 3 - j) % 2
          choices = mask[flag] == 1 ? [options[world[flag]]] : options
          possible.concat(choices.compact)
          break unless choices.include?(nil)
          possible << nil if j == 3
        end
        possible
      end.uniq
    end
    raise unless results.uniq.sort_by(&:inspect) == projections.last.sort_by(&:inspect)
    # From the independent traces, record exactly which shared reads disagree.
    conflicts = [0, 1].repeated_permutation(4).map do |path|
      answer = sites.each_with_index.filter_map { |options, j| options[path[j]] }.public_send(name)
      [answer, (path[0] ^ path[2]) + 2 * (path[1] ^ path[3])]
    end
    predicates.each do |p|
      safe = results.all? { p.fetch(_1) }
      certified = projections.map { |out| out.all? { p.fetch(_1) } }
      raise if certified.any? && !safe
      bad = conflicts.filter_map { |value, conflict| conflict unless p.fetch(value) }.uniq
      learned = masks.map { |mask| bad.all? { |bits| (bits & mask) != 0 } }
      raise unless learned == certified
      counts[certified] += 1
    end
  end
  warn "#{name} #{counts.inspect}"
end
puts DATA.read
__END__
-- A trace records the branch read at each site, including skipped emissions.
variable {Site Flag V : Type}
def conflicts (key : Site → Flag) (path : Site → Bool) (f : Flag) : Prop :=
  ∃ i j, key i = f ∧ key j = f ∧ path i ≠ path j

def permitted (key : Site → Flag) (split : Flag → Prop) (path : Site → Bool) : Prop :=
  ∃ world : Flag → Bool, ∀ i, split (key i) → path i = world (key i)

theorem consistent (key : Site → Flag) (split : Flag → Prop) (path : Site → Bool) :
    permitted key split path ↔ ¬ ∃ f, split f ∧ conflicts key path f := by
  constructor
  · rintro ⟨w, hw⟩ ⟨f, hs, i, j, hi, hj, ne⟩
    exact ne (by grind)
  · intro no
    classical
    refine ⟨fun f => decide (∃ j, key j = f ∧ path j = true), ?_⟩
    intro i hs
    simp only
    cases e : path i with
    | true => simp [show ∃ j, key j = key i ∧ path j = true from ⟨i, rfl, e⟩]
    | false =>
      have absent : ¬ ∃ j, key j = key i ∧ path j = true := by
        rintro ⟨j, hj, yes⟩
        exact no ⟨key i, hs, i, j, rfl, hj, by grind⟩
      simp [absent]

theorem guard_exact (key : Site → Flag) (split : Flag → Prop)
    (evaluate : (Site → Bool) → V) (P : V → Prop) :
    (∀ path, permitted key split path → P (evaluate path)) ↔
    (∀ path, ¬P (evaluate path) → ∃ f, split f ∧ conflicts key path f) := by
  simp only [consistent]
  grind

#print axioms guard_exact
