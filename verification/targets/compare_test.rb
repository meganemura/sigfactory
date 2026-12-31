# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "compare"
require_relative "run_folder"

class CompareTest < Minitest::Test
  STAY = RunFolder.error("app/models/parcel.rb", 3, "Type `(::String | nil)` does not have method `strip`")
  GONE = RunFolder.error("app/models/parcel.rb", 9, "Type `(::Integer | nil)` does not have method `zero?`")
  CAME = RunFolder.error("app/models/crate.rb", 2, "Type `(::Integer | nil)` does not have method `zero?`")
  WARNING = RunFolder.error("app/models/crate.rb", 5, "Cannot find the declaration of constant: `Stamp`", severity: "warning")

  def test_the_errors_of_the_last_stage_that_one_run_alone_has
    Dir.mktmpdir do |dir|
      first = RunFolder.write("#{dir}/first", last: [STAY, GONE, WARNING], earlier: [CAME], untyped: 40)
      second = RunFolder.write("#{dir}/second", last: [STAY, CAME], untyped: 37)
      assert_equal [
        "with_candidates 2 errors -> with_candidates 2 errors",
        "untyped calls 40 -> 37",
        "only in the first (1):",
        "  app/models/parcel.rb:9:4 Ruby::NoMethod Type `(::Integer | nil)` does not have method `zero?`",
        "only in the second (1):",
        "  app/models/crate.rb:2:4 Ruby::NoMethod Type `(::Integer | nil)` does not have method `zero?`"
      ], Compare.lines(first, second)
    end
  end

  # An error moved by one column is another error.
  def test_an_error_at_another_column_is_another_error
    Dir.mktmpdir do |dir|
      first = RunFolder.write("#{dir}/first", last: [STAY])
      second = RunFolder.write("#{dir}/second", last: [STAY.merge(column: 5)])
      lines = Compare.lines(first, second)
      assert_includes lines, "only in the first (1):"
      assert_includes lines, "only in the second (1):"
    end
  end

  def document(ref: nil, sigfactory: "a" * 40, check: [], errors: [], untyped: 40, renamable: 30, groups: { "no_type" => 50, "fixed" => 20 })
    line = ->(path, number, message) { { "path" => path, "line" => number, "column" => 4, "severity" => "error", "id" => "Ruby::NoMethod", "message" => message } }
    { "target" => "parcels", "sigfactory" => sigfactory, "ref" => ref, "status" => 0, "stage" => "with_candidates",
      "errors" => errors.size, "untyped_calls" => 900, "lines" => errors.map { line.(*_1) },
      "gem" => { "status" => 0, "check_lines" => check.size, "untyped_calls" => untyped, "lines" => check.map { line.(*_1) } },
      "renamable" => { "status" => 0, "asked" => 100, "renamable" => renamable, "renamable_with_other_assumptions" => 2,
                       "refused" => 100 - renamable - 2, "groups" => groups, "fixed_names" => 20, "free_renamable" => renamable } }.compact
  end

  def test_an_executable_override_can_change_the_checker_even_with_the_same_gem
    gem = { "version" => "0.4.11", "flags" => [] }
    first = document(ref: "trial").merge("scarp" => gem.merge("executable_override" => true))
    second = document.merge("scarp" => gem)
    assert_equal ["  trial aaaaaaa used SCARP_EXECUTABLE: the recorded version identifies the gem only"],
                 Compare.documents_lines(first, second).grep(/SCARP_EXECUTABLE/)
  end

  # A branch run read against a main run, from the documents the workflow
  # keeps: each check line one side alone has, and the counts of each.
  def test_two_kept_documents
    Dir.mktmpdir do |dir|
      stay = ["app/models/parcel.rb", 3, "Type `(::String | nil)` does not have method `strip`"]
      gone = ["app/models/parcel.rb", 9, "Type `(::Integer | nil)` does not have method `zero?`"]
      came = ["app/models/crate.rb", 2, "Type `(::Integer | nil)` does not have method `zero?`"]
      branch = "#{dir}/branch.json"
      main = "#{dir}/main.json"
      File.write(branch, JSON.generate(document(ref: "fix-crate", sigfactory: "b" * 40, check: [stay, came], untyped: 37, renamable: 33,
                                                groups: { "no_type" => 47, "interface" => 18 }, errors: [came])))
      File.write(main, JSON.generate(document(check: [stay, gone], errors: [came])))
      assert_equal [
        "parcels: fix-crate bbbbbbb -> main aaaaaaa",
        "  gem check lines 2 -> 2, untyped calls 37 -> 40",
        "  check lines only in the first (1):",
        "    app/models/crate.rb:2:4 Ruby::NoMethod Type `(::Integer | nil)` does not have method `zero?`",
        "  check lines only in the second (1):",
        "    app/models/parcel.rb:9:4 Ruby::NoMethod Type `(::Integer | nil)` does not have method `zero?`",
        "  renamable 35/100 -> 32/100",
        "  free names 33/80 -> 30/80",
        "  refusals 65 -> 68: fixed 0 -> 20, interface 18 -> 0, no_type 47 -> 50",
        "  pipeline errors 1 -> 1, untyped calls 900 -> 900",
        "  pipeline errors only in the first (0):",
        "  pipeline errors only in the second (0):"
      ], Compare.lines(branch, main)
    end
  end

  def test_rename_with_tests_has_its_own_counts_and_flags
    first = document
    second = document
    first["renamable_tests"] = document(groups: { "no_type" => 48, "fixed" => 20 }).fetch("renamable").merge("scarp_flags" => [])
    second["renamable_tests"] = document(renamable: 31, groups: { "no_type" => 47, "fixed" => 20 }).fetch("renamable").merge("scarp_flags" => ["--past-nil"])
    lines = Compare.documents_lines(first, second)
    assert_includes lines, "  renamable 32/100 -> 32/100"
    assert_includes lines, "  renamable with tests scarp flags: none -> --past-nil"
    assert_includes lines, "  renamable with tests 32/100 -> 33/100"
    assert_includes lines, "  free names with tests 30/80 -> 31/80"
    assert_includes lines, "  refusals with tests 68 -> 67: fixed 20 -> 20, no_type 48 -> 47"
    assert_includes Compare.documents_lines(document, second), "  renamable with tests: none -> ok"
    assert_includes Compare.documents_lines(first, document), "  renamable with tests: ok -> none"

    second["renamable_tests"] = { "status" => 1 }
    failed = Compare.documents_lines(first, second)
    assert failed.any? { _1.include?("renamable_tests incomplete") }
    refute failed.any? { _1.include?("32/100") }
  end

  def test_changes_to_scarp_in_kept_documents
    first = document.merge("scarp" => { "version" => "0.4.11", "flags" => [] })
    second = document.merge("scarp" => { "version" => "0.4.13", "flags" => ["--past-nil"] })
    second["renamable"]["scarp_flags"] = %w[--past-nil --exact-joins]
    lines = Compare.documents_lines(first, second)
    assert_includes lines, "  scarp version: 0.4.11 -> 0.4.13"
    assert_includes lines, "  check scarp flags: none -> --past-nil"
    assert_includes lines, "  renamable scarp flags: not recorded -> --exact-joins --past-nil"
    assert_includes lines, "  renamable 32/100 -> 32/100"

    first["renamable"]["scarp_flags"] = %w[--exact-joins --past-nil]
    first["scarp"] = second["scarp"]
    assert_equal Compare.documents_lines(document, document), Compare.documents_lines(first, second)
  end

  # Two kept run folders compare the targets both hold, and a failed run
  # says so in place of counts.
  def test_two_kept_run_folders
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/branch", "#{dir}/main"])
      File.write("#{dir}/branch/parcels.json", JSON.generate(document(ref: "fix-crate").merge("status" => 1)))
      File.write("#{dir}/main/parcels.json", JSON.generate(document))
      File.write("#{dir}/main/crates.json", JSON.generate(document.merge("target" => "crates")))
      assert_equal ["parcels: fix-crate aaaaaaa -> main aaaaaaa", "  fix-crate aaaaaaa failed (exit 1)"],
                   Compare.lines("#{dir}/branch", "#{dir}/main")
    end
  end

  def test_a_folder_with_no_stage_stops
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "portable.json"), JSON.generate({ summary: {} }))
      error = assert_raises(RuntimeError) { Compare.lines(dir, dir) }
      assert_match(/holds no stage with diagnostics/, error.message)
    end
  end
end
