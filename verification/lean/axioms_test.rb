# frozen_string_literal: true

# Holds Axioms.lean to its answers on made-up files: a proof on Lean's usual
# axioms passes, and each way that `lean` accepts a proof of nothing is
# named, though `lean` itself ends well for it.

require "minitest/autorun"
require "open3"
require "tmpdir"

class AxiomsTest < Minitest::Test
  def setup
    skip "lean is not on the PATH" unless system("lean", "--version", out: File::NULL, err: File::NULL)
  end

  # Compiles the texts in one folder and gives what the check says of them.
  def check(**texts)
    Dir.mktmpdir do |folder|
      texts.each do |name, text|
        File.write(File.join(folder, "#{name}.lean"), text)
        printed, status = Open3.capture2e({ "LEAN_PATH" => folder }, "lean", "-o", "#{name}.olean", "#{name}.lean", chdir: folder)
        assert status.success?, printed
      end
      printed, status = Open3.capture2e("lean", "--run", File.join(__dir__, "Axioms.lean"), *texts.keys.map { "#{_1}.olean" }, chdir: folder)
      [status.success?, printed]
    end
  end

  def test_a_proof_on_the_usual_axioms_passes
    assert_equal [true, ""], check(Stamp: <<~LEAN)
      theorem either (p : Prop) : p ∨ ¬p := Classical.em p
      theorem sum : 3 + 3 = 6 := by decide
    LEAN
  end

  def test_each_proof_of_nothing_is_named
    { "theorem ink : 1 = 2 := sorry" => /Stamp\.olean: ink stands on \[sorryAx\]/,
      "private theorem ink : 1 = 2 := sorry" => /ink stands on \[sorryAx\]/,
      "axiom ink : 1 = 2" => /ink is an axiom of the file's own/,
      "theorem ink : 10 * 10 = 100 := by native_decide" => /ink.* is an axiom of the file's own/,
      "module\ntheorem ink : 1 = 2 := sorry" => /is a `module`/ }.each do |text, said|
      passed, printed = check(Stamp: "#{text}\n")
      refute passed, text
      assert_match said, printed
    end
  end

  # The one that imports the axiom passes by itself, so the file that has it
  # must be handed over too.
  def test_the_file_that_has_the_axiom_is_the_one_named
    passed, printed = check(Ink: "axiom ink : 1 = 2\n", Stamp: "import Ink\ntheorem stamp : 1 = 2 := ink\n")
    refute passed
    assert_equal ["Ink.olean: ink is an axiom of the file's own"], printed.lines(chomp: true)
  end
end
