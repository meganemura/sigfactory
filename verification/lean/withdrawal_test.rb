# frozen_string_literal: true

# Compare the dependency-only loop with Lean. No Rails boot, wrapper
# obstructions or RBS rendering enter this comparison.
require "hegel"
require "minitest/autorun"
require "open3"
require "tmpdir"
require "set"
require_relative "../../lib/sigfactory/contracts"

class WithdrawalTest < Minitest::Test
  include Hegel::Syntax::Methods
  C = Sigfactory::Contracts

  def check_graph(edges, initial)
    members = edges.each_with_index.map do |deps, i|
      C::Member.new(owner: "A", name: "m#{i}", by: deps.map { "A#m#{_1}" },
                    gem: "a", path: "a.rb", shape: "", type: "() -> String", defined_by: nil,
                    statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)
    end
    typed = members.values_at(*initial)
    keys = typed.map(&:method_name)
    loop do
      lost = C.withdrawn(typed, members).map { _1.first.method_name }
      break if lost.empty?

      size = typed.size
      typed.reject! { lost.include?(_1.method_name) }
      assert_operator typed.size, :<, size
    end

    rows = members.map { %Q[| "#{_1.method_name}" => #{_1.by.to_json}] }
    source = <<~LEAN
      open Withdrawal in
      def graph : Graph := { members := #{members.map(&:method_name).to_json}, byKey := fun k => match k with
        #{rows.join("\n  ")}
        | _ => [] }
      #guard Withdrawal.accepts graph #{keys.to_json} #{typed.map(&:method_name).to_json}
    LEAN
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Check.lean")
      File.write(file, File.read(File.join(__dir__, "Withdrawal.lean")) + "\n" + source)
      log, status = Open3.capture2e("lean", file)
      assert status.success?, "#{source}\n#{log}"
    end
  end

  def test_chain_breaks_and_cycle_with_self_and_external_edges_survives
    check_graph([[], [0], [1], [3, 4, 9], [3]], [1, 2, 3, 4])
  end

  def test_selected_methods
    Hegel.test(test_cases: 8, database: nil) do |tc|
      pick = -> { tc.draw(integers(min_value: 0, max_value: 15)) }
      subset = ->(mask) { (0...4).select { mask[_1] == 1 } }
      check_graph(Array.new(4) { subset.call(pick.call) }, subset.call(pick.call))
    end
  end
end
