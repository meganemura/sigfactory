# frozen_string_literal: true

require_relative "query_space"

# The inspected side is in encounter order, beginning at the requested end.
# Membership bits model nonempty groups. nil here denotes an empty group.
tokens = [nil, true, false]
train = (0..2).flat_map { |n| tokens.repeated_permutation(n).to_a }
rows = train.product([false, true], [false, true]).flat_map do |seen, done, nullable|
  value = seen.compact.first
  facts = [!value.nil?, value != false, done, nullable]
  tails = done ? [[]] : train
  tails.map do |rest|
    answer = (seen + rest).compact.first
    [facts, (answer.nil? ? nullable : answer) ? :safe : :unsafe]
  end
end
rules = QuerySpace.infer(rows.uniq).select { |_, tags| tags == [:safe] }.keys
warn "#{rows.size} observations #{rules.inspect}"
groups = (0..3).flat_map { |n| [true, false].repeated_permutation(n).to_a }
%w[first last].each do |method|
  counts = Array.new(4, 0)
  gains = Array.new(4, 0)
  inspections = 0
  groups.repeated_permutation(3) do |xs|
    order = method == "first" ? xs : xs.reverse
    fields = order.map { _1.public_send(method) }
    actual = xs.flat_map(&:itself).public_send(method)
    [false, true].each do |nullable|
      baseline = fields.compact.all? && (fields.compact.any? || nullable)
      inspections += (order.index { !_1.empty? } || 2) + 1
      counts.each_index do |limit|
        value = fields.take(limit).compact.first
        facts = [!value.nil?, value != false, limit == xs.size, nullable]
        next unless rules.any? { |r| QuerySpace.matches?(r, facts) }

        raise unless actual.nil? ? nullable : actual
        counts[limit] += 1
        gains[limit] += 1 unless baseline
      end
    end
  end
  warn "#{method} covered=#{counts} gains=#{gains} inspections=#{inspections}"
end

terms = rules.map do |cube|
  args = cube.zip(%w[found acceptable done nullable]).filter_map do |b, f|
    "#{b ? '' : '¬'}#{f}" unless b.nil?
  end
  "(#{args.join(' ∧ ')})"
end
puts <<~LEAN
  def learned (found acceptable done nullable : Prop) : Prop :=
    #{terms.join(" ∨\n  ")}
LEAN
puts <<~LEAN
  def checkSeen {V : Type} (seen : Option (Option V)) (done : Prop)
      (P : Option V → Prop) :=
    learned (seen ≠ none) (∀ v, seen = some v → P v) done (P none)

  theorem exact_check {V : Type} (seen : Option (Option V)) (done : Prop)
      (P : Option V → Prop) (bad : ∃ x, ¬P x) :
      checkSeen seen done P ↔
      ∀ more : Option (Option V), (done → more = none) → P (seen.or more).join := by
    unfold checkSeen learned
    cases seen with
    | some v =>
      simp only [Option.or, Option.join]
      grind
    | none =>
      simp only [Option.or]
      constructor
      · intro h more stop
        have hd : done := by grind
        rw [stop hd]
        change P none
        grind
      · intro h
        have hn : P none := h none (fun _ => rfl)
        have hd : done := by
          apply Classical.byContradiction
          intro openTail
          obtain ⟨x, hx⟩ := bad
          exact hx (h (some x) (fun done => False.elim (openTail done)))
        grind

  #print axioms exact_check
LEAN
%w[first last].each do |method|
  op, order = method == "first" ? ["head?", "seen ++ rest"] : ["getLast?", "rest ++ seen"]
  puts <<~LEAN
    theorem partial_#{method} {V : Type} (seen rest : List (List (Option V)))
        (done : Prop) (stop : done → rest = []) (P : Option V → Prop)
        (ok : checkSeen seen.flatten.#{op} done P) :
        P ((#{order}).flatten.#{op}).join := by
      rw [List.flatten_append, List.#{op}_append]
      by_cases bad : ∃ x, ¬P x
      · apply (exact_check _ _ _ bad).mp ok
        intro hd
        simp [stop hd]
      · grind

    #print axioms partial_#{method}
  LEAN
end
