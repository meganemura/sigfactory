# frozen_string_literal: true

require_relative "compare_derived"

keys = %w[nil bool ::Integer ::Float ::String ::Symbol ::Shop::Cart]
groups = (1..2).flat_map { |n| keys.repeated_permutation(n).to_a }
cases = groups.product(groups)
expected = CompareDerived.lean_answers(cases.map { |a, b| { "leftArms" => a, "rightArms" => b } })
actual = cases.map { |a, b| Sigfactory::PlanReader.same_arms?(a, b) }
raise "union comparison mismatch" unless expected == actual
raise "unexpected equality" unless actual == cases.map { |a, b| a.uniq.sort == b.uniq.sort }
puts JSON.generate(pairs: cases.size, same: actual.count(true), mismatches: 0)
