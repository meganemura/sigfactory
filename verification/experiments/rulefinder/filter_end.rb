# frozen_string_literal: true

require_relative "query_space"

values = [nil, false, 0, :tea]
policies = [false, true].repeated_permutation(values.size).map { values.zip(_1).to_h }
predicates = [false, true].repeated_permutation(values.size).map { values.zip(_1).to_h }
puts File.read(File.join(__dir__, "FilterModel.txt"))

%w[first last].each do |name|
  masks = policies
  (1..2).each do |length|
    values.repeated_permutation(length) do |xs|
      observed = xs.filter_map(&:itself).public_send(name)
      masks = masks.select { |policy| xs.select { policy.fetch(_1) }.public_send(name) == observed }
    end
    warn "#{name} through #{length} => #{masks.size}"
  end
  raise unless masks.one?
  keep = masks.first
  warn "keep #{keep}"
  raise unless keep.fetch(0) == keep.fetch(:tea)

  panel = lambda do |inputs|
    counts = Hash.new(0)
    inputs.each do |xs|
      emitted = xs.select { keep.fetch(_1) }
      result = xs.filter_map(&:itself).public_send(name)
      raise unless result == emitted.public_send(name)
      predicates.each do |p|
        facts = [emitted.all? { p.fetch(_1) }, !emitted.empty?, p.fetch(nil), p.fetch(false)]
        counts[[facts, p.fetch(result) ? :safe : :unsafe]] += 1
      end
    end
    counts
  end
  train = panel.call((0..2).flat_map { |n| values.repeated_permutation(n).to_a })
  held = panel.call(values.repeated_permutation(5))
  rules = QuerySpace.infer(train.keys).select { |_, tags| tags == [:safe] }.keys
  accepted = held.select { |(w, _), _| rules.any? { |cube| QuerySpace.matches?(cube, w) } }
  raise unless accepted.keys.all? { |_, t| t == :safe }
  wrong = values.repeated_permutation(5).count do |xs|
    xs.compact.public_send(name) != xs.filter_map(&:itself).public_send(name)
  end
  warn "#{name} #{rules.inspect}, #{accepted.values.sum}/#{held.sum { |(_, t), n| t == :safe ? n : 0 }} of #{held.values.sum}; compact errors #{wrong}"
  op = name == "first" ? "head?" : "getLast?"
  terms = rules.map do |cube|
    args = cube.zip(%w[typed emitted nilOK _falseOK]).filter_map { |b, f| "(#{b ? '' : '¬'}#{f})" unless b.nil? }
    "(#{args.join(' ∧ ')})"
  end
  puts <<~LEAN
    namespace Filter#{name.capitalize}

    def retained {V : Type} : Value V → Bool
      | .nilVal => #{keep.fetch(nil)}
      | .falseVal => #{keep.fetch(false)}
      | .other _ => #{keep.fetch(0)}

    theorem policy {V : Type} (v : Value V) :
        truth v = (if retained v then some v else none) := by cases v <;> rfl

    def learned (typed emitted nilOK _falseOK : Prop) :=
      #{terms.join(" ∨\n  ")}

    theorem sound {A V : Type} (xs : List A) (block : A → Value V) (P : Value V → Prop)
        (h : learned (∀ x ∈ xs, retained (block x) = true → P (block x))
          (∃ x ∈ xs, retained (block x) = true) (P .nilVal) (P .falseVal)) :
        P (((xs.filterMap (truth ∘ block)).#{op}).getD .nilVal) := by
      unfold learned at h
      cases e : (xs.filterMap (truth ∘ block)).#{op} with
      | none =>
        have empty := List.filterMap_eq_nil_iff.mp (List.#{op}_eq_none_iff.mp e)
        have no : ¬ ∃ x ∈ xs, retained (block x) = true := by
          rintro ⟨x, hx, yes⟩
          have eq := empty x hx
          simp [Function.comp, policy, yes] at eq
        change P .nilVal
        grind
      | some v =>
        obtain ⟨x, hx, eq⟩ := List.mem_filterMap.mp (List.mem_of_#{op} e)
        simp only [Function.comp_apply, policy] at eq
        split at eq
        · change P v
          grind
        · contradiction

    theorem excludes_false {A V : Type} (xs : List A) (block : A → Value V) :
        (((xs.filterMap (truth ∘ block)).#{op}).getD .nilVal) ≠ .falseVal := by
      apply sound xs block (fun v => v ≠ .falseVal)
      have all : ∀ x ∈ xs, retained (block x) = true → block x ≠ .falseVal := by
        intro x _ hx eq
        rw [eq] at hx
        contradiction
      unfold learned
      grind

    #print axioms sound
    #print axioms excludes_false
    end Filter#{name.capitalize}
  LEAN
end
