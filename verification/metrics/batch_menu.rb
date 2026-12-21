# frozen_string_literal: true

require_relative "batch_diff"

module BatchMenu
  extend self
  include BatchDiff

  def stored(rows, inputs)
    inputs.reduce(rows) do |acc, row|
      acc.any? { |x| x[0] == row[0] || x[1] == row[1] } ? acc : [row, *acc]
    end.sort
  end

  def search(left, right, actions, observer: nil)
    owner, xs = extract(left)
    other, ys = extract(right)
    return :unsupported unless xs && ys && owner == other && actions.size <= 12

    menu = actions.map do |source|
      target, entries = extract(source, singleton: true)
      return :unsupported unless target == owner
      entries.first
    end.uniq
    bounds = [xs, ys, menu].map { "example : ∀ x ∈ #{literal(_1)}, inRange x := by unfold inRange; decide" }
    # Only propose candidates here. Lean checks both reachability and difference.
    multiple = false
    (0..menu.size).each do |size|
      menu.combination(size) do |rows|
        next unless [0, 1].all? { |key| rows.map { _1[key] }.uniq.size == size }
        after = stored(rows, xs)
        multiple ||= after.size > rows.size + 1
        next if after == stored(rows, ys)

        table = literal(rows)
        proof = <<~LEAN
          example : ∃ inputs : List Entry, inputs ⊆ #{literal(menu)} ∧
              (∀ x ∈ inputs, inRange x) ∧
              ¬ (#{literal(xs)}.foldl accept (inputs.foldl accept [])).Perm
                (#{literal(ys)}.foldl accept (inputs.foldl accept [])) := by
            have ok : admissible #{table} := by unfold admissible inRange; decide
            refine ⟨#{literal(rows.reverse)}, by decide, by unfold inRange; decide, ?_⟩
            have built : #{literal(rows.reverse)}.foldl accept [] = #{table} := buildTable _ ok
            rw [built]
            decide
        LEAN
        SelectorReplay.verify(["import Outbox", "open Sigfactory.Outbox", *bounds, proof])
        yield rows.reverse if block_given?
        return :changed_from_menu
      end
    end
    # Limit exponential kernel work. Larger negative searches stay open.
    return :no_witness_found if menu.size > 4 || xs.size + ys.size > 16

    proof = <<~LEAN
      theorem storage (steps : List Entry) (allowed : steps ⊆ #{literal(menu)})
          (rng : ∀ x ∈ steps, inRange x) :
          (#{literal(xs)}.foldl accept (steps.foldl accept [])).Perm
            (#{literal(ys)}.foldl accept (steps.foldl accept [])) :=
        menuPreserved #{literal(menu)} #{literal(xs)} #{literal(ys)}
          (by decide) (by decide) steps allowed rng
    LEAN
    status = :preserved_from_menu
    if observer == :first && multiple
      status = :first_unverified
    elsif observer
      result = observer == :first ? "a.head? = b.head?" : "a.length = b.length"
      check = if observer == :first
        <<~LEAN
          have ok := (menuReachable #{literal(menu)} rows).mpr ⟨steps, allowed, rng, rfl⟩
          have bound := menuFirstBound #{literal(menu)} #{literal(xs)} (by decide)
            (by decide) rows ok.1 ok.2
          exact (firstAcross rows _ _ ok.1 (by unfold inRange; decide) same).mpr bound
        LEAN
      else
        "exact fun a b ha hb => (returningIds rows _ _ same a b ha hb).2"
      end
      proof += <<~LEAN
        example (steps : List Entry) (allowed : steps ⊆ #{literal(menu)})
            (rng : ∀ x ∈ steps, inRange x) :
            ∀ a b : List Nat, a.Perm ((winners (steps.foldl accept []) #{literal(xs)}).map Entry.id) →
              b.Perm ((winners (steps.foldl accept []) #{literal(ys)}).map Entry.id) →
              #{result} := by
          let rows := steps.foldl accept []
          have same := storage steps allowed rng
          #{check.gsub("\n", "\n  ")}
      LEAN
      status = :preserved_read
    end
    SelectorReplay.verify(["import Outbox", "open Sigfactory.Outbox", *bounds, proof])
    status
  end
end
