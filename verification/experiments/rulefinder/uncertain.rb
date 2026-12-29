# frozen_string_literal: true

require_relative "query_space"

values = [nil, false, 0, :tea]
choices = (1..4).flat_map { |n| values.combination(n).to_a }
predicates = [true, false].repeated_permutation(4).map { values.zip(_1).to_h }

def facts(options, p, rest)
  [options.select(&:itself).all? { p.fetch(_1) }, options.any? { !_1 }, rest]
end

# Learn one step from two sites. The suffix guarantee comes from its own oracle.
rows = choices.product(choices, predicates).map do |front, back, p|
  rest = back.all? { |y| p.fetch([y].filter_map(&:itself).first) }
  safe = front.product(back).all? { |xs| p.fetch(xs.filter_map(&:itself).first) }
  [facts(front, p, rest), safe ? :safe : :unsafe]
end
rules = QuerySpace.infer(rows.uniq).select { |_, tags| tags == [:safe] }.keys
warn "#{rows.size} training, #{rows.uniq.size} distinct rows, #{rules.inspect}"

def predict(sites, p, limit, rules)
  return p.fetch(nil) if sites.empty?
  return false if limit.zero?

  rest = predict(sites.drop(1), p, limit - 1, rules)
  w = facts(sites.first, p, rest)
  rules.any? { |cube| QuerySpace.matches?(cube, w) }
end

def measure(inputs, predicates, rules, name)
  counts = Array.new(inputs.first.size + 1, 0)
  gains = Array.new(counts.size, 0)
  safe = baseline = failures = 0
  inputs.each do |sites|
    outputs = sites.first.product(*sites.drop(1)).map { |xs| xs.filter_map(&:itself).public_send(name) }.uniq
    ordered = name == :first ? sites : sites.reverse
    predicates.each do |p|
      actual = outputs.all? { p.fetch(_1) }
      safe += 1 if actual
      old = sites.flatten.select(&:itself).all? { p.fetch(_1) } &&
        (p.fetch(nil) || sites.any?(&:all?))
      baseline += 1 if old
      raise if old && !actual
      counts.each_index do |limit|
        verdict = predict(ordered, p, limit, rules)
        raise if verdict && !actual
        raise if limit == sites.size && verdict != actual
        counts[limit] += 1 if verdict
        gains[limit] += 1 if verdict && !old
      end
      first_possible = ordered.find(&:any?)
      naive = first_possible ? first_possible.select(&:itself).all? { p.fetch(_1) } : p.fetch(nil)
      failures += 1 if naive && !actual
    end
  end
  warn "#{name} #{inputs.size * predicates.size} cases, safe=#{safe} old=#{baseline} budgets=#{counts} naive_errors=#{failures} gains=#{gains}"
end

%i[first last].each do |name|
  measure(choices.repeated_permutation(3).to_a, predicates, rules, name)
  measure(values.map { [_1] }.repeated_permutation(5).to_a, predicates, rules, name)
end

terms = rules.map do |cube|
  args = cube.zip(%w[localOK skips restOK]).filter_map { |b, f| "(#{b ? '' : '¬'}#{f})" unless b.nil? }
  "(#{args.join(' ∧ ')})"
end
puts File.read(File.join(__dir__, "FilterModel.txt"))
puts "def step (localOK skips restOK : Prop) := #{terms.join(' ∨ ')}"
puts DATA.read
__END__

abbrev Site (V : Type) := { s : List (Value V) // s ≠ [] }
variable {V : Type}

def runs : List (Site V) → List (Value V) → Prop
  | [], ys => ys = []
  | s :: ss, ys => ∃ x ∈ s.val, ∃ tail, runs ss tail ∧ ys = x :: tail

theorem live (ss : List (Site V)) : ∃ ys, runs ss ys := by
  induction ss with
  | nil => exact ⟨[], rfl⟩
  | cons s ss ih =>
    obtain ⟨tail, h⟩ := ih
    obtain ⟨x, hx⟩ := List.exists_mem_of_ne_nil s.val s.property
    exact ⟨x :: tail, x, hx, tail, h, rfl⟩

def check (P : Value V → Prop) : List (Site V) → Prop
  | [] => P .nilVal
  | s :: ss => step (∀ x ∈ s.val, ∀ y, truth x = some y → P y)
      (∃ x ∈ s.val, truth x = none) (check P ss)

def result (xs : List (Value V)) :=
  (xs.filterMap truth).head?.getD .nilVal

theorem exact_first (P : Value V → Prop) (ss : List (Site V)) :
    check P ss ↔ ∀ ys, runs ss ys → P (result ys) := by
  induction ss with
  | nil => simp [check, runs, result]
  | cons s ss ih =>
    rw [check, step, ih]
    constructor
    · rintro h ys ⟨x, hx, tail, ht, rfl⟩
      cases e : truth x with
      | none =>
        have good : P (result tail) := by grind
        simpa [result, List.filterMap_cons, e] using good
      | some y =>
        have good : P y := by grind
        simpa [result, List.filterMap_cons, e] using good
    · intro safe
      have localOK : ∀ x ∈ s.val, ∀ y, truth x = some y → P y := by
        intro x hx y e
        obtain ⟨tail, ht⟩ := live ss
        have good := safe (x :: tail) ⟨x, hx, tail, ht, rfl⟩
        simpa [result, List.filterMap_cons, e] using good
      by_cases skip : ∃ x ∈ s.val, truth x = none
      · obtain ⟨x, hx, e⟩ := skip
        right
        refine ⟨localOK, ?_⟩
        intro tail ht
        have good := safe (x :: tail) ⟨x, hx, tail, ht, rfl⟩
        simpa [result, List.filterMap_cons, e] using good
      · exact .inl ⟨localOK, skip⟩

theorem exact_last (P : Value V → Prop) (ss : List (Site V)) :
    check P ss.reverse ↔ ∀ ys : List (Value V), runs ss.reverse ys.reverse →
      P ((ys.filterMap truth).getLast?.getD .nilVal) := by
  rw [exact_first]
  constructor
  · intro h ys hr
    simpa [result, List.filterMap_reverse] using h ys.reverse hr
  · intro h ys hr
    simpa [result, List.filterMap_reverse] using h ys.reverse (by simpa using hr)

#print axioms exact_first
#print axioms exact_last

def budget (P : Value V → Prop) : Nat → List (Site V) → Prop
  | _, [] => P .nilVal
  | 0, _ :: _ => False
  | n + 1, s :: ss => step (∀ x ∈ s.val, ∀ y, truth x = some y → P y)
      (∃ x ∈ s.val, truth x = none) (budget P n ss)

theorem budget_sound (P : Value V → Prop) (n : Nat) (ss : List (Site V)) :
    budget P n ss → check P ss := by
  induction n generalizing ss with
  | zero => cases ss <;> simp [budget, check]
  | succ n ih =>
    cases ss with
    | nil => simp [budget, check]
    | cons s ss =>
      have h := ih ss
      rw [budget, check]
      unfold step
      grind

#print axioms budget_sound
