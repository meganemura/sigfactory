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

  def search(left, right, actions)
    owner, xs = extract(left)
    other, ys = extract(right)
    return :unsupported unless xs && ys && owner == other && actions.size <= 12

    menu = actions.map do |source|
      target, entries = extract(source, singleton: true)
      return :unsupported unless target == owner
      entries.first
    end.uniq
    # Only propose candidates here. Lean checks both reachability and difference.
    (0..menu.size).each do |size|
      menu.combination(size) do |rows|
        next unless [0, 1].all? { |key| rows.map { _1[key] }.uniq.size == size }
        next if stored(rows, xs) == stored(rows, ys)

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
        bounds = [xs, ys, menu].map { "example : ∀ x ∈ #{literal(_1)}, inRange x := by unfold inRange; decide" }
        SelectorReplay.verify(["import Outbox", "open Sigfactory.Outbox", *bounds, proof])
        yield rows.reverse if block_given?
        return :changed_from_menu
      end
    end
    :no_witness_found
  end
end
