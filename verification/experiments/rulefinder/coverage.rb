# frozen_string_literal: true

require_relative "query_space"

puts File.read(File.join(__dir__, "QueryModel.txt"))
rows = QuerySpace::WORLDS.uniq
puts "def covered (t p s z : Bool) (a : Tag) : Prop :="
puts rows.map { |bits, tag|
  tests = %w[t p s z].zip(bits).map { |k, b| "#{k} = #{b}" }
  "  (#{(tests + ["a = .#{tag}"]).join(' ∧ ')})"
}.join(" ∨\n")
puts <<~LEAN
  theorem coverage (t p s z : Bool) (a : Tag) :
      Run t p s z a ↔ covered t p s z a := by
    constructor
    · intro h
      cases h <;> unfold covered <;> grind
    · unfold covered
      rintro (#{Array.new(rows.size, '⟨rfl, rfl, rfl, rfl, rfl⟩').join(' | ')})
      all_goals constructor <;> simp

  #print axioms coverage
LEAN
