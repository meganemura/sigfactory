# frozen_string_literal: true

class ShopBadText
  def to_s = 42
end

# Candidate sets cover possible hits and misses independently.
def panel(good)
  [true, false].repeated_permutation(7).filter_map do |hit, miss, value_ok, default_ok, plain, safe, nil_hit|
    next unless hit || miss
    bad = ShopBadText.new
    outcomes = []
    good.each do |v|
      outcomes << { tea: value_ok ? v : bad }[:tea] if hit
      outcomes << Hash.new(plain ? nil : (default_ok ? v : bad))[:tea] if miss
    end
    outcomes << { tea: nil }[:tea] if hit && nil_hit
    facts = [hit, miss, value_ok, default_ok, plain, safe, nil_hit]
    [facts, outcomes.all? { |x| (safe ? x&.to_s : x.to_s).is_a?(String) }]
  end
end

def covers(c, facts)
  c.zip(facts).all? { |v, b| v.nil? || v == b }
end

train = panel([0, :tea, ""])
held = panel([false, [], {}, 0.5, "tea"])
# Label unsafe worlds. Minimal explanations for failure become exclusion clauses.
cubes = [true, false, nil].repeated_permutation(7).select do |cube|
  rows = train.select { |facts, _| covers(cube, facts) }
  rows.any? && rows.none?(&:last)
end
minimal = cubes.reject { |c| c.each_index.any? { |i| !c[i].nil? && cubes.include?(c.dup.tap { _1[i] = nil }) } }
unsafe = train.reject(&:last)
minimal = (1..minimal.size).lazy.map do |n|
  minimal.combination(n).find { |cs| unsafe.all? { |facts, _| cs.any? { covers(_1, facts) } } }
end.find(&:itself)
raise unless held.all? { |facts, y| minimal.none? { covers(_1, facts) } == y }
warn "#{train.size} #{held.count(&:last)} safe #{minimal}"
terms = minimal.map do |c|
  bits = c.zip(%w[hit miss valOK defaultOK plain safe nilHit]).filter_map { |b, n| "#{n} = #{b}" unless b.nil? }
  "¬ (#{bits.join(' ∧ ')})"
end
puts <<~LEAN
  inductive Source where | nilVal | good | bad
  def text (safe : Bool) : Source → Bool
    | .nilVal => !safe
    | .good => true
    | .bad => false
  theorem indexText (hit miss valOK defaultOK plain safe nilHit : Bool)
      (possible : hit = true ∨ miss = true) :
      ((hit = true → nilHit = true → text safe .nilVal = true) ∧
       (hit = true → text safe (if valOK then .good else .bad) = true) ∧
       (miss = true → text safe (if plain then .nilVal else if defaultOK then .good else .bad) = true))
        ↔ #{terms.join(' ∧ ')} := by
    cases hit <;> cases miss <;> cases valOK <;> cases defaultOK <;>
      simp only [text] <;> grind
  #print axioms indexText
LEAN
