# frozen_string_literal: true

require_relative "break_race"

groups = { all: ->(i, j) { true }, le: ->(i, j) { i <= j }, lt: ->(i, j) { i < j },
           ge: ->(i, j) { i >= j }, gt: ->(i, j) { i > j } }
scores = { left: :first, right: :last, low: :min, high: :max }
grammar = groups.keys.product(scores.keys, [:min, :max])
fits = %i[a b normal].to_h { [_1, grammar.dup] }

def panels(table, sets)
  sets.each do |set|
    labels = set.map { |i, j| table[i][j] }.uniq
    yield set, labels
  end
end

def grid(n)
  gaps = (0..n).to_a
  gaps.product(gaps)
end

def observed(xs, method)
  gaps = (0..xs.size).to_a
  gaps.map { |i| gaps.map { |j| race(xs, method, i, j) } }
end

train = 0
[true, false].repeated_permutation(2) do |xs|
  table = observed(xs, :any?)
  panels(table, grid(2).combination(2)) do |set, labels|
    train += 1
    fits.each do |y, rules|
      rules.select! do |g, s, dir|
        eligible = set.select { |i, j| groups[g].call(i, j) }
        key = ->(pair) { pair.public_send(scores[s]) }
        best = eligible.map(&key).public_send(dir)
        eligible.select { key.call(_1) == best }.all? { |i, j| (table[i][j] == y) == labels.include?(y) } &&
          (!eligible.empty? || !labels.include?(y))
      end
    end
  end
end
warn "#{train} #{fits}"
%i[any? none? all? one?].each do |m|
  total = 0
  excess = Hash.new(0)
  [0, nil].repeated_permutation(3) do |xs|
    table = observed(xs, m)
    panels(table, grid(3).combination(3)) do |set, labels|
      total += 1
      a, b = set.map(&:first).minmax
      c, d = set.map(&:last).minmax
      fits.each do |y, rules|
        rules.each do |g, s, dir|
          eligible = set.select { |i, j| groups[g].call(i, j) }
          pair = eligible.public_send("#{dir}_by") { _1.public_send(scores[s]) }
          raise unless (!!pair && table.dig(*pair) == y) == labels.include?(y)
        end
        corners = { a: table[a][d], b: table[b][c], normal: table[b][d] }
        excess[y] += 1 if corners[y] == y && !labels.include?(y)
      end
    end
  end
  warn "#{m} #{total} #{excess}"
end

fits.each do |y, rules|
  g, s, dir = rules.first
  guard = { le: "i ≤ j", gt: "i > j", all: "True" }.fetch(g)
  score = { left: "i", right: "j", low: "min i j" }.fetch(s)
  best = dir == :min ? "≤" : "≥"
  puts <<~LEAN
    theorem coupled_#{y} (cut : Nat) (S T : Nat → Nat → Prop)
        (valid : ∀ i j, T i j → S i j)
        (cover : ∀ i j, S i j → #{guard} →
          ∃ u v, T u v ∧ #{guard.tr('ij','uv')} ∧ #{score.gsub(/\b[ij]\b/) { _1.tr('ij','uv') }} #{best} #{score}) :
        (∃ i j, S i j ∧ race cut i j = .#{y}) ↔
        (∃ i j, T i j ∧ race cut i j = .#{y}) := by
      constructor
      · rintro ⟨i, j, h, e⟩
        unfold race at e
        have hg : #{guard} := by grind
        obtain ⟨u, v, ht, ho, hs⟩ := cover i j h hg
        exact ⟨u, v, ht, by unfold race; grind⟩
      · rintro ⟨i, j, ht, e⟩
        exact ⟨i, j, valid i j ht, e⟩
    #print axioms coupled_#{y}
  LEAN
end
