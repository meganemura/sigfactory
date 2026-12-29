# frozen_string_literal: true

require_relative "keyed_merge"

def signatures(n, method)
  keys = (0...n).to_a
  probes = [[]] + keys.product([false, true]).map { [_1] }
  states = [nil, false, true].repeated_permutation(n).map do |bits|
    keys.filter_map { |k| [k, bits[k]] unless bits[k].nil? }
  end
  sigs = states.map do |prefix|
    states.map { |suffix| summary(prefix + suffix).map(&:last).public_send(method) }
  end
  columns = probes.map { states.index(_1) }
  (0..columns.size).each do |k|
    fits = columns.each_index.to_a.combination(k).select do |indices|
      sigs.map { |s| indices.map { |i| s[columns[i]] } }.uniq.size == sigs.uniq.size
    end
    next if fits.empty?
    warn "#{method} #{n} #{states.size} #{sigs.uniq.size} #{fits}"
    return fits.map { |is| probes.values_at(*is) }
  end
  raise
end

(1..4).each do |n|
  fits = signatures(n, :one?)
  raise unless fits.first == [[]] + (0...n).map { |k| [[k, true]] }
end

puts <<~LEAN
  def total (xs : List (K × Bool)) := (xs.filter Prod.snd).length
  def keysOf (xs : List (K × Bool)) := xs.map Prod.fst
  def extra (s : List K) (xs : List (K × Bool)) :=
    (xs.filter (fun p => p.2 && decide (p.1 ∉ s))).length

  theorem splitTotal (x y : List (K × Bool)) :
      total (scan [] (x ++ y)) =
      total (scan [] x) + extra (keysOf (scan [] x)) (scan [] y) := by
    rw [← mergeExact]
    simp [mergeKeys, total, extra, keysOf, List.filter_filter]

  theorem zeroExtra (s : List K) (h : ∀ k, k ∈ s) (xs : List (K × Bool)) :
      extra s xs = 0 := by simp [extra, h]

  theorem sameExtra (s t : List K) (h : ∀ k, k ∈ s ↔ k ∈ t) (xs : List (K × Bool)) :
      extra s xs = extra t xs := by simp [extra, h]

  theorem probeOne (x y : List (K × Bool)) :
      (∀ z, total (scan [] (x ++ z)) = 1 ↔ total (scan [] (y ++ z)) = 1) ↔
      ((total (scan [] x) = 1 ↔ total (scan [] y) = 1) ∧
       ∀ k, total (scan [] (x ++ [(k,true)])) = 1 ↔ total (scan [] (y ++ [(k,true)])) = 1) := by
    constructor
    · intro h
      exact ⟨by simpa using h [], fun k => h [(k,true)]⟩
    · rintro ⟨h, g⟩ z
      simp only [splitTotal] at g ⊢
      simp [scan, extra, List.filter_cons] at g
      generalize total (scan [] x) = a, total (scan [] y) = b at *
      generalize keysOf (scan [] x) = s, keysOf (scan [] y) = t at *
      by_cases eq : a = b ∧ a ≤ 1
      · have he : ∀ k, k ∈ s ↔ k ∈ t := by
          intro k
          specialize g k
          split at g <;> split at g <;> grind
        rw [sameExtra s t he, eq.1]
      · have hs : a = 0 → ∀ k, k ∈ s := by
          intro ha k
          specialize g k
          split at g <;> split at g <;> grind
        have ht : b = 0 → ∀ k, k ∈ t := by
          intro hb k
          specialize g k
          split at g <;> split at g <;> grind
        have ls := fun ha => zeroExtra s (hs ha) (scan [] z)
        have lt := fun hb => zeroExtra t (ht hb) (scan [] z)
        grind
  #print axioms probeOne
LEAN
