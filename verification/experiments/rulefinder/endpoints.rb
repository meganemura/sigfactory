# frozen_string_literal: true

require_relative "query_space"

def groups(max)
  (0..max).flat_map { |n| [true, false].repeated_permutation(n).to_a }
end

def panel(inputs, endpoint)
  counts = Hash.new(0)
  inputs.each do |xs|
    kept = xs.reject(&:empty?)
    facts = [kept.all?(&:first), kept.all?(&:last), kept.any?]
    result = xs.flat_map(&:itself).public_send(endpoint)
    [false, true].each do |nullable|
      counts[[facts + [nullable], (result.nil? ? nullable : result) ? :safe : :unsafe]] += 1
    end
  end
  counts
end

train = (0..2).flat_map { |n| groups(2).repeated_permutation(n).to_a }
test = groups(3).repeated_permutation(3).to_a
%w[first last].each do |endpoint|
  rows = panel(train, endpoint)
  held = panel(test, endpoint)
  rules = QuerySpace.infer(rows.keys).select { |_, tags| tags == [:safe] }.keys
  predictions = held.select { |(w, _), _| rules.any? { |cube| QuerySpace.matches?(cube, w) } }
  raise unless predictions.keys.all? { |_, t| t == :safe }
  warn "#{endpoint} #{rows.values.sum} training, #{held.values.sum} held, #{held.sum { |(_, t), n| t == :safe ? n : 0 }} safe, #{predictions.values.sum} certified, #{rules.inspect}"
  op = endpoint == "first" ? "head?" : "getLast?"
  terms = rules.map do |cube|
    args = cube.zip(%w[left right emitted nullable]).filter_map do |b, f|
      "#{b ? '' : '¬'}#{f}" unless b.nil?
    end
    "(#{args.join(' ∧ ')})"
  end
  puts <<~LEAN
    namespace #{endpoint.capitalize}Result

    def learned (left right emitted nullable : Prop) :=
      #{terms.join(" ∨\n  ")}

    theorem endpoint {V : Type} (xs : List (List V)) (v : V)
        (h : xs.flatten.#{op} = some v) : ∃ g ∈ xs, g.#{op} = some v := by
      induction xs with
      | nil => simp at h
      | cons g gs ih =>
        rw [List.flatten_cons, List.#{op}_append] at h
        have either : g.#{op} = some v ∨ gs.flatten.#{op} = some v := by
          cases a : g.#{op} <;> cases b : gs.flatten.#{op} <;> simp_all
        rcases either with e | e
        · exact ⟨g, by simp, e⟩
        · obtain ⟨p, mem, eq⟩ := ih e
          exact ⟨p, List.mem_cons_of_mem _ mem, eq⟩

    theorem sound {A V : Type} (source : List A) (emit : A → List (Option V))
        (P : Option V → Prop)
        (h : learned (∀ g ∈ source.map emit, ∀ v, g.head? = some v → P v)
          (∀ g ∈ source.map emit, ∀ v, g.getLast? = some v → P v)
          (∃ g ∈ source.map emit, g ≠ []) (P none)) :
        P ((source.flatMap emit).#{op}).join := by
      let xs := source.map emit
      rw [List.flatMap_def]
      change P (xs.flatten.#{op}).join
      unfold learned at h
      cases e : xs.flatten.#{op} with
      | none =>
        have empty : ∀ g ∈ source.map emit, g = [] :=
          List.flatten_eq_nil_iff.mp (List.#{op}_eq_none_iff.mp e)
        simp only [Option.join]
        grind
      | some v =>
        obtain ⟨g, mem, he⟩ := endpoint xs v e
        have nonempty : g ≠ [] := by intro heq; simp [heq] at he
        change g ∈ source.map emit at mem
        change P v
        grind

    #print axioms sound
    end #{endpoint.capitalize}Result
  LEAN
end
