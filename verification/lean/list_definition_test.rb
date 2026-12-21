# frozen_string_literal: true

require "minitest/autorun"
require_relative "selection"

class ListDefinitionTest < Minitest::Test
  def test_chunk_boundaries_preserve_duplicates_and_order
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Lists.lean")
      source = [0, 1, 256, 257, 512, 4001].map do |size|
        terms = Array.new(size) { |i| (i % 251).to_s }
        name = "terms#{size}"
        VerifiedGeneration.list_definition(name, "Nat", terms) +
          "#guard #{name} == (List.range #{size}).map (fun i => i % 251)\n"
      end.join
      File.write(file, source)
      log, status = Open3.capture2e("lean", file)
      assert status.success?, log
    end
  end

  def test_large_rounds_preserve_global_dependencies
    keys = Array.new(4001) { |i| "key#{i}" }
    states = [keys, keys.take(4000), keys[1...-1]]
    source = File.read(File.join(__dir__, "Withdrawal.lean")) + <<~LEAN

      open Withdrawal
      def graph : Graph where
        members := (List.range 4001).map fun i => "key" ++ toString i
        byKey k := if k == "key0" then ["key4000"] else []
        ahead k := if k == "key4000" then [.other] else []
      #{VerifiedGeneration.withdrawal_checks(states)}
      #guard graph.members == roundKeys0
      #guard !accepts graph roundKeys0 roundKeys1
    LEAN
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Rounds.lean")
      File.write(file, source)
      log, status = Open3.capture2e("lean", file)
      assert status.success?, log
    end
  end

  def test_checks_every_transition_even_when_final_state_is_unchanged
    checks = VerifiedGeneration.withdrawal_checks([%w[a b], %w[b a], %w[a b]])
    assert_equal ["#guard round graph roundKeys0 == roundKeys1",
                  "#guard round graph roundKeys1 == roundKeys2",
                  "#guard accepts graph roundKeys0 roundKeys2"], checks.lines.grep(/^#guard/).map(&:chomp)
    assert_raises(ArgumentError) { VerifiedGeneration.withdrawal_checks([]) }
  end
end
