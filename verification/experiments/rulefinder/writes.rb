# frozen_string_literal: true

require_relative "query_space"

symbols = [nil, 0, :tea]
predicates = [true, false].repeated_permutation(3).map { symbols.zip(_1).to_h }
# Every Boolean input has one or both possible successors.
updates = [[0], [1], [0, 1]].repeated_permutation(2).to_a
pairs = [0, 1].repeated_permutation(2).to_a
rows = {}
[:first, :last].each do |endpoint|
  counts = Hash.new { |h, key| h[key] = [0, 0, 0] }
  symbols.repeated_permutation(4) do |a, b, c, d|
    results = pairs.map { |x, y| [[a, b][x], [c, d][y]].filter_map(&:itself).public_send(endpoint) }
    predicates.each do |p|
      good = results.map { p.fetch(_1) }
      updates.each do |update|
        may = pairs.map { |x, y| update[x].include?(y) }
        safe = may.zip(good).all? { |live, ok| !live || ok }
        rows[[may + good, safe ? :safe : :unsafe]] = true
        stable = good[0] && good[3]
        tally = counts[update]
        tally[0] += 1 if safe
        tally[1] += 1 if stable && !safe
        tally[2] += 1 if safe && !good.all?
      end
    end
  end
  warn "#{endpoint} #{counts.inspect}"
  warn "totals #{counts.values.transpose.map(&:sum)}"
end
rules = QuerySpace.infer(rows.keys).select { |_, t| t == [:safe] }.keys
warn "#{rows.size} distinct, #{rules.size} guards"
rules.each { |cube| warn cube.inspect }

def cubes(rows)
  QuerySpace.infer(rows).select { |_, t| t == [:safe] }.keys
end

def covered?(guards, facts)
  guards.any? { |cube| QuerySpace.matches?(cube, facts) }
end

universe = [true, false].repeated_permutation(8).map do |bits|
  live, ok = bits.each_slice(4).to_a
  [bits, live.each_index.all? { |i| !live[i] || ok[i] } ? :safe : :unsafe]
end
total = universe.select { |bits, _| (bits[0] || bits[1]) && (bits[2] || bits[3]) }
warn "initial false positives #{total.count { |w, t| t == :unsafe && covered?(rules, w) }}"
repair = rows.keys
loop do
  bad = total.find { |w, t| t == :unsafe && covered?(rules, w) }
  break unless bad
  warn "refine #{bad.first}"
  live, expected = bad.first.each_slice(4).to_a
  # Second site can capture the first read, realizing non-separable truth tables.
  observed = pairs.map do |old, now|
    [old, now].each_with_index.filter_map do |value, j|
      next if j.zero?
      old == value ? 0 : :tea
    end.first
  end
  raise unless [0, :tea].any? { |v| observed.map { _1 == v } == expected }
  raise unless live.zip(expected).include?([true, false])
  repair << bad
  rules = cubes(repair)
end
warn "repaired #{rules.size}, missing #{total.count { |w, t| t == :safe && !covered?(rules, w) }}"
warn "partial missing #{universe.count { |w,t| t == :safe && !covered?(rules,w) }}"
rules = cubes(universe)
warn "extended #{rules.size} guards"
raise unless universe.all? { |w, t| covered?(rules, w) == (t == :safe) }

labels = %w[ff ft tf tt]
atoms = %w[live ok].product(labels).map { |kind, pair| kind + pair }
terms = rules.map do |cube|
  args = cube.zip(atoms).filter_map { |b, f| "(#{b ? '' : '¬'}#{f})" unless b.nil? }
  "(#{args.join(' ∧ ')})"
end
puts <<~LEAN
  def learned (#{atoms.join(" ")} : Prop) :=
    #{terms.join(" ∨\n  ")}

  theorem exact_update (R : Bool → Bool → Prop) (good : Bool → Bool → Prop) :
      learned (R false false) (R false true) (R true false) (R true true)
        (good false false) (good false true) (good true false) (good true true) ↔
      ∀ b c, R b c → good b c := by
    unfold learned
    constructor
    · intro h b c
      cases b <;> cases c <;> grind
    · intro h
      have h00 := h false false
      have h01 := h false true
      have h10 := h true false
      have h11 := h true true
      by_cases a : R false false <;> by_cases b : R false true <;> grind (splits := 32)

  #print axioms exact_update
LEAN
