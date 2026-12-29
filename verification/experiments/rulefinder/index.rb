# frozen_string_literal: true

require_relative "pools"

def examples(inputs, indices)
  inputs.product(indices.to_a).map do |(src, xs, _), i|
    facts = [!src.include?(:foreign)] + [-1, 0, 1].map { |k| i < k * xs.size }
    [facts, xs[i] || :absent]
  end
end

cases = QuerySpace::CASES
full = examples(cases.select { |_, _, limit| limit.nil? }, -4..4)
rules = QuerySpace.infer(full.uniq)
warn "full #{full.size} -> #{full.uniq.size} rows -> #{rules.size} rules"
QueryPools::POOLS.each do |name, pool|
  sample = cases.values_at(*pool.map(&:first))
  trial = examples(sample, -4..4).uniq
  learned = QuerySpace.infer(trial)
  unsafe = learned.count do |cube, target|
    full.uniq.any? { |w, tag| QuerySpace.matches?(cube, w) && !target.include?(tag) }
  end
  warn "#{name} rows=#{trial.size} exact=#{rules == learned} unsafe=#{unsafe}"
  raise unless rules == learned && unsafe.zero?
end
rules.each { |cube, target| warn "#{cube} => #{target}" }

puts File.read(File.join(__dir__, "IndexModel.txt"))
conditions = ["t = true", "i < -(xs.length : Int)", "i < 0", "i < (xs.length : Int)"]
rules.each_with_index do |(cube, target), k|
  guards = conditions.zip(cube).filter_map do |expr, bit|
    next if bit.nil?
    bit ? "(#{expr})" : "¬(#{expr})"
  end
  goal = target.map { "lookup xs i = .#{_1}" }.join(" ∨ ")
  puts <<~LEAN
    theorem index_#{k} (xs : List Bool) (i : Int) (t : Bool)
        (typed : t = true → ∀ x ∈ xs, x = true) :
        #{(guards + [goal]).join(" → ")} := by
      have casesOf := lookup_cases xs i t typed
      grind
    #print axioms index_#{k}
  LEAN
end
