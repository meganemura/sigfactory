# frozen_string_literal: true

# Probe one free key, filling all others with a common truth value.
def observe_middle(left, middle, right, method)
  events = left + middle + right
  keys = events.map(&:first).each
  events.map(&:last).uniq { keys.next }.public_send(method)
end

def probe_columns(n, method)
  ks = (0...n).to_a
  states = [nil, false, true].repeated_permutation(n).map do |row|
    ks.filter_map { |k| [k, row[k]] unless row[k].nil? }
  end
  probes = [false, true].product([nil, false, true])
  columns = probes.map do |fill, tail|
    states.map do |xs|
      ks.map do |k|
        left = (ks - [k]).product([fill])
        observe_middle(left, xs, tail.nil? ? [] : [[k, tail]], method)
      end
    end
  end
  fits = probes.each_index.to_a.combination(2).select do |i, j|
    columns[i].zip(columns[j]).uniq.size == states.size
  end
  warn "#{method} #{n} #{states.size} #{fits}"
  fits.map { |pair| probes.values_at(*pair) }
end

puts <<~LEAN
  variable {K : Type} [DecidableEq K]
  abbrev Profile (K : Type) := K → Option Bool
  def surround (l x r : Profile K) : Profile K :=
    fun k => (l k).or ((x k).or (r k))

  def isolate (k : K) (fill : Bool) : Profile K :=
    fun j => if j = k then none else some fill
  def tailAt (k : K) (v : Option Bool) : Profile K :=
    fun j => if j = k then v else none

  theorem separate (obs : Profile K → Prop) (f : Bool) (u v : Option Bool)
      (localTest : ∀ (x : Profile K) k t,
        obs (surround (isolate k f) x (tailAt k t)) ↔ (x k).or t = some (!f))
      (dist : ∀ a b : Option Bool,
        (a.or u = some (!f) ↔ b.or u = some (!f)) →
        (a.or v = some (!f) ↔ b.or v = some (!f)) → a = b)
      (x y : Profile K) :
      (∀ l r, obs (surround l x r) ↔ obs (surround l y r)) ↔ x = y := by
    constructor
    · intro h
      funext k
      apply dist
      · simpa only [localTest] using h (isolate k f) (tailAt k u)
      · simpa only [localTest] using h (isolate k f) (tailAt k v)
    · rintro rfl
      simp
LEAN

%w[any none all one].each do |op|
  fits = (2..4).map { |n| probe_columns(n, "#{op}?".to_sym) }.reduce(:&)
  (f, u), (g, v) = fits.first
  raise unless f == g
  tail = ->(t) { t.nil? ? "none" : "(some #{t})" }
  obs = { "any" => "∃ k, x k = some true", "none" => "¬ ∃ k, x k = some true",
          "all" => "¬ ∃ k, x k = some false",
          "one" => "∃ k, x k = some true ∧ ∀ j, x j = some true → j = k" }.fetch(op)
  negate = %w[none all].include?(op)
  puts <<~LEAN
    def middle_#{op} (x : Profile K) : Prop := #{obs}
    theorem distinguish_#{op} (x y : Profile K) :
        (∀ l r, middle_#{op} (surround l x r) ↔ middle_#{op} (surround l y r)) ↔ x = y := by
      have h := separate (K := K) (fun p => #{negate ? '¬' : ''} middle_#{op} p) #{f} #{tail.call(u)} #{tail.call(v)}
      have localObs : ∀ (p : Profile K) k t,
          (#{negate ? '¬' : ''} middle_#{op} (surround (isolate k #{f}) p (tailAt k t))) ↔
            (p k).or t = some #{!f} := by
        intro p k t
        have e : ∀ j, surround (isolate k #{f}) p (tailAt k t) j = some #{!f} ↔
            j = k ∧ (p k).or t = some #{!f} := by
          intro j
          by_cases a : j = k <;> simp [surround, isolate, tailAt, a, Option.or]
        simp [middle_#{op}, e] <;> grind
      have h' := h localObs (by
        intro a b
        cases a with
        | none => cases b <;> simp [Option.or] <;> grind
        | some a => cases a <;> cases b <;> simp [Option.or] <;> grind) x y
      simpa [show ∀ p q : Prop, (¬p ↔ ¬q) ↔ (p ↔ q) by grind] using h'
    #print axioms distinguish_#{op}
  LEAN
end
