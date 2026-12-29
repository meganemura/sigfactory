# frozen_string_literal: true

require_relative "query_space"

def facts(options)
  [0, 1, 2].map { |n| options.include?(n) }
end

def outputs(groups)
  [[]].product(*groups).map { |_, *counts| counts.sum }.uniq
end

small = (0..2).to_a.repeated_combination(2).to_a
rows = small.product(small).map do |a, b|
  totals = outputs([a, b])
  [facts(a) + facts(b), totals]
end
rules = [0, 1].map do |target|
  training = rows.map { |w, totals| [w, totals.include?(target) ? :yes : :no] }
  QuerySpace.infer(training).select { |_, ts| ts == [:yes] }.keys
end
warn "initial #{rules.inspect}"

# A whole suffix can realize more than two counts. Include missing small
# counts even when the suffix itself has a live execution.
domain = (1..4).flat_map { |n| (0..3).to_a.combination(n).to_a }
wide = domain.product(domain).map { |a, b| [facts(a) + facts(b), outputs([a, b])] }
def predict(rules, w)
  rules.any? { |cube| QuerySpace.matches?(cube, w) }
end
rules = [0, 1].map do |target|
  errors = wide.count { |w, totals| predict(rules[target], w) != totals.include?(target) }
  training = wide.map { |w, totals| [w, totals.include?(target) ? :yes : :no] }
  fixed = QuerySpace.infer(training).select { |_, ts| ts == [:yes] }.keys
  warn "target=#{target} initial errors=#{errors}/#{wide.size} repaired=#{fixed.inspect}"
  fixed
end

stats = Hash.new(0)
(0..5).to_a.repeated_combination(2).to_a.repeated_permutation(3) do |groups|
  actual = outputs(groups)
  summary = groups.reverse.reduce([true, false]) do |tail, head|
    rules.map do |cubes|
      raise unless cubes.all? { |c| c[5].nil? }
      predict(cubes, facts(head) + tail + [false])
    end
  end
  raise unless summary == facts(actual).take(2)
  stats[:total] += 1
  stats[:can_one] += 1 if summary.last
  stats[:interval_error] += 1 if (actual.min..actual.max).cover?(1) && !summary.last
end
warn stats.inspect
rules.each_with_index do |cubes, target|
  names = %w[l0 l1 l2 r0 r1 r2]
  terms = cubes.map do |cube|
    cube.zip(names).filter_map { |b, f| "(#{b ? '' : '¬'}#{f})" unless b.nil? }.join(" ∧ ")
  end
  raise if terms.join.include?("2")
  params = %w[l0 l1 r0 r1].map { |f| terms.join.include?(f) ? f : "_#{f}" }
  puts "def learned#{target} (#{params.join(" ")} : Prop) := #{terms.map { "(#{_1})" }.join(' ∨ ')}"
end
puts DATA.read
__END__

def possible : List (Nat × Nat) → Nat → Prop
  | [], n => n = 0
  | (a,b) :: rest, n => ∃ m, possible rest m ∧ (n = a + m ∨ n = b + m)

def summary : List (Nat × Nat) → Prop × Prop
  | [] => (True, False)
  | (a,b) :: rest =>
    let p := summary rest
    (learned0 (a = 0 ∨ b = 0) (a = 1 ∨ b = 1) p.1 p.2,
     learned1 (a = 0 ∨ b = 0) (a = 1 ∨ b = 1) p.1 p.2)

theorem singleton_exact (groups : List (Nat × Nat)) :
    ((summary groups).1 ↔ possible groups 0) ∧
    ((summary groups).2 ↔ possible groups 1) := by
  induction groups with
  | nil => simp [summary, possible]
  | cons g gs ih =>
    obtain ⟨a,b⟩ := g
    simp only [summary, learned0, learned1, ih.1, ih.2, possible]
    constructor
    · constructor
      · intro h
        exact ⟨0, by grind⟩
      · rintro ⟨m, hm, h⟩
        have : m = 0 := by omega
        subst m
        grind
    · constructor
      · rintro (h | h)
        · exact ⟨1, by grind⟩
        · exact ⟨0, by grind⟩
      · rintro ⟨m, hm, h⟩
        have : m = 0 ∨ m = 1 := by omega
        grind

#print axioms singleton_exact
