# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "../../../lib/sigfactory/reading/sources"

class ForwardedSearchTest < Minitest::Test
  VALUES = [nil, false, true, :token].freeze

  # Program, statements and three distinct occurrences of the same integer.
  CASES = <<~LEAN
    open ArrayPredicate ForwardedSearch
    def steps : List Step :=
      let vs : List Value := [.absent, .no, .yes, .other]
      vs.map Step.give ++ vs.map Step.escape

    def tag : Value → Nat
      | .absent => 0
      | .no => 1
      | .yes => 2
      | .other => 3

    #eval show IO Unit from do
      for a in steps do
        for b in steps do
          for c in steps do
            for d in steps do
              for e in steps do
                let rest := Forest.node d .empty (.node e .empty .empty)
                let children := Forest.node c .empty rest
                let root := Forest.node a (.node b children .empty) .empty
                let (answer, count) := search root (.no, 0)
                IO.println s!"{tag answer} {count}"
  LEAN

  def predictions
    lean = File.expand_path("../../lean", __dir__)
    folder = "../experiments/array_predicates"
    Dir.mktmpdir do |dir|
      log, status = Open3.capture2e("lean", "-R", folder, "-o", File.join(dir, "Fold.olean"), "#{folder}/Fold.lean", chdir: lean)
      assert status.success?, log
      model = File.read(File.join(__dir__, "Search.lean")) + CASES
      rows, status = Open3.capture2e({ "LEAN_PATH" => dir }, "lean", "--stdin", stdin_data: model, chdir: lean)
      flunk rows unless status.success?
      rows.lines.map { |line| line.split.map { Integer(_1) } }
    end
  end

  def test_forwarded_break
    root = Prism.parse("1; 1; 1").value
    order = [root, root.statements, *root.statements.body]
    rows = predictions
    assert_equal 8**5, rows.size
    (0...8).to_a.repeated_permutation(5).with_index do |plan, i|
      tag, count = rows.fetch(i)
      assert_includes 1..order.size, count
      [false, true].each do |explicit|
        seen = []
        answer = Sigfactory::Reading::Sources.any?(root) do |node|
          seen << node
          step = plan.fetch(seen.size - 1)
          value = VALUES.fetch(step % 4)
          break value if step >= 4
          next value if explicit

          value
        end
        assert VALUES.fetch(tag).equal?(answer), plan.inspect
        assert_equal order.take(count).map(&:object_id), seen.map(&:object_id), plan.inspect
      end
    end
  end
end
