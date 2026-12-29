# frozen_string_literal: true

require_relative "query_space"

def examples(lengths, requests)
  rows = Hash.new(0)
  lengths.each do |n|
    [true, false].repeated_permutation(2 * n) do |bits|
      pairs = bits.each_slice(2).to_a
      xs = pairs.flat_map { |x, y| [x, y] }
      guarantees = [pairs.all?(&:first), pairs.all?(&:last)]
      requests.each do |js|
        selected = xs.values_at(*js)
        inside, missing = js.partition { |i| (-xs.size...xs.size).cover?(i) }
        uses = [inside.any?(&:even?), inside.any?(&:odd?), missing.any?]
        [true, false].each do |nullable|
          safe = selected.all? { |v| v.nil? ? nullable : v }
          rows[[guarantees + [nullable] + uses, safe ? :safe : :unsafe]] += 1
        end
      end
    end
  end
  rows
end

train = examples(0..2, (0..3).flat_map { |n| (-5..5).to_a.repeated_permutation(n).to_a })
rules = QuerySpace.infer(train.keys).select { |_, t| t == [:safe] }.keys
warn "#{train.values.sum} training, #{train.size} rows, #{rules.size} positive guards"
rules.each { |r| warn r.inspect }
test = examples([3], (-7..7).to_a.repeated_permutation(3).to_a)
covered = test.select { |(w, _), _| rules.any? { |cube| QuerySpace.matches?(cube, w) } }
raise unless covered.keys.all? { |_, t| t == :safe }
safe_count = test.sum { |(_, tag), count| tag == :safe ? count : 0 }
warn "held-out safe=#{safe_count}"
warn "#{test.values.sum} held out, #{covered.values.sum} certified by guards"
puts File.read(File.join(__dir__, "NullableModel.txt"))
puts File.read(File.join(__dir__, "PairModel.txt"))
atoms = %w[firstOK secondOK nilOK usesFirst usesSecond misses]
guards = rules.map do |cube|
  terms = cube.zip(atoms).filter_map { |bit, name| "#{bit ? '' : '¬'}#{name}" unless bit.nil? }
  "(#{terms.join(' ∧ ')})"
end
puts <<~LEAN
  def learned (#{atoms.join(' ')} : Prop) : Prop :=
    #{guards.join(" ∨\n  ")}

  theorem simplify (#{atoms.join(' ')} : Prop) :
      learned #{atoms.join(' ')} ↔
      ((usesFirst → firstOK) ∧ (usesSecond → secondOK) ∧ (misses → nilOK)) := by
    unfold learned
    grind

  theorem selected_type {V : Type} (xs : List (Option V × Option V))
      (js : List Int) (P : Option V → Prop)
      (h : learned (∀ p ∈ xs, P p.1) (∀ p ∈ xs, P p.2) (P none)
        (∃ i ∈ js, inside xs.length i ∧ i % 2 = 0)
        (∃ i ∈ js, inside xs.length i ∧ i % 2 = 1)
        (∃ i ∈ js, ¬inside xs.length i)) :
      ∀ v ∈ js.map (fun i => (slot (expand xs) i).join), P v := by
    obtain ⟨fst, snd, miss⟩ := (simplify _ _ _ _ _ _).mp h
    intro v hv
    obtain ⟨i, hi, rfl⟩ := List.mem_map.mp hv
    rcases select_pair xs i with ⟨out, e⟩ | ⟨valid, p, mem, eq⟩
    · rw [e]
      exact miss ⟨i, hi, out⟩
    · rcases eq with ⟨par, e⟩ | ⟨par, e⟩
      · rw [← e]
        exact fst ⟨i, hi, valid, par⟩ p mem
      · rw [← e]
        exact snd ⟨i, hi, valid, par⟩ p mem

  #print axioms selected_type
LEAN
