# frozen_string_literal: true

require_relative "predicate_break"

def windows(method, alphabet, lengths)
  lengths.flat_map do |n|
    alphabet.repeated_permutation(n).flat_map do |xs|
      hits = (0..n).map { |i| observe(method, xs.take(i), xs.drop(i)) }
      (0..n).flat_map do |lo|
        (lo..n).map do |hi|
          slice = hits[lo..hi]
          [[slice.first, slice.last, slice[slice.size / 2], hits.last],
           [slice.include?(true), slice.include?(false)]]
        end
      end
    end
  end
end

%i[any? none? all? one?].each do |m|
  train = windows(m, [true, false], 0..4)
  held = windows(m, [nil, false, 0, ""], [6])
  warn "#{m} #{train.size} #{held.size} #{held.map(&:last).tally}"
  op = m.to_s.delete_suffix("?")
  [true, false].each_with_index do |hit, j|
    fits = (0..3).to_a.product([true, false]).select do |i, b|
      train.all? { |facts, labels| (facts[i] == b) == labels[j] }
    end
    warn "#{hit} #{fits.inspect}"
    raise unless fits.one?
    i, b = fits.first
    raise unless held.all? { |facts, labels| (facts[i] == b) == labels[j] }
    endpoint = ["pre", "(pre ++ mid)"].fetch(i)
    witness = ["[], mid", "mid, []"].fetch(i)
    puts <<~LEAN
      theorem window_#{op}_#{hit} {A : Type} (z : A) (pre mid : List Bool) :
          (∃ l r, mid = l ++ r ∧ run z .#{op} false (pre ++ l) #{hit ? "=" : "≠"} .inr z) ↔
          run z .#{op} false #{endpoint} #{b ? "=" : "≠"} .inr z := by
        constructor
        · rintro ⟨l, r, rfl, h⟩
          simp [reaches_#{op}] at *
          omega
        · intro h
          exact ⟨#{witness}, by simp, by simpa using h⟩
      #print axioms window_#{op}_#{hit}
    LEAN
  end
end
