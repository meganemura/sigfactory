# frozen_string_literal: true

require "test_helper"
require_relative "ci_impact"

class CIImpactTest < Minitest::Test
  def test_review_wiring_keeps_the_probe_and_queue_tests
    paths = CIImpact::TOOLING + [".github/workflows/reviews.yml"]
    files = CIImpact::PROBE_TESTS | CIImpact::CALLERS
    refute CIImpact.full_tests?(paths)
    assert CIImpact.full?(paths)
    assert_equal files, CIImpact.tests(paths, files, {})
    assert CIImpact.full_tests?(paths + ["test/test_helper.rb"])
    assert CIImpact.full_tests?(paths + ["lib/sigfactory.rb"])
  end

  def test_commands_keep_their_callers_even_when_they_are_slow
    files = CIImpact::CALLERS + %w[test/shop_test.rb]
    paths = %w[bin/lane Archspec.rb verification/lean/LedgerMain.lean .github/workflows/ci.yml]
    [paths, %w[bin/changelog AGENTS.md test/changelog_test.rb], %w[bin/review-pending]].each do |changed|
      refute CIImpact.full_tests?(changed)
      assert CIImpact.full?(changed)
      assert_equal CIImpact::CALLERS, CIImpact.tests(changed, files, JSON.parse(File.read("test/times.json")))
    end
    %w[lib/sigfactory/signatures.rb Gemfile.lock bin/test test/test_helper.rb test/fixture/shop/Gemfile
       test/probes/topic/cases.rb test/unknown.rb verification/unknown/check.rb].each do |file|
      assert CIImpact.full_tests?(paths + [file]), file
    end
  end

  def test_review_commands_and_the_draft_fixture_keep_their_suites
    review = %w[bin/queue bin/probe test/queue_tool_test.rb AGENTS.md .github/workflows/reviews.yml]
    draft = %w[bin/check-hand test/check_hand_test.rb test/probes/lazy-collections/draft.rb]
    [[review, CIImpact::PROBE_TESTS], [draft, CIImpact::HAND_TESTS]].each do |paths, required|
      refute CIImpact.full_tests?(paths)
      assert CIImpact.full?(paths)
      assert_equal required, CIImpact.tests(paths, required, {})
      assert CIImpact.full_tests?(paths + ["test/probes/lazy-collections/cases.rb"])
    end
  end

  def test_probe_changes_keep_all_probes_and_the_tools_that_read_their_results
    [%w[bin/probe], %w[bin/probe test/probe_tool_test.rb], %w[bin/probe .github/workflows/reviews.yml]].each do |paths|
      assert CIImpact.full?(paths)
      refute CIImpact.full_tests?(paths)
      files = CIImpact::PROBE_TESTS + %w[test/shop_test.rb]
      selected = CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
      assert_equal CIImpact::PROBE_TESTS, selected
    end
    %w[lib/sigfactory/cli.rb test/shop_facts.rb test/fixture/shop/Gemfile test/test_helper.rb
       test/probes/places/cases.rb .github/workflows/ci.yml test/definitions_test.rb].each do |path|
      assert CIImpact.full_tests?(["bin/probe", path]), path
    end
  end

  def test_check_hand_keeps_both_shop_suites_and_the_standalone_tests
    paths = %w[bin/check-hand test/draft_helpers_shop_test.rb changelog/unreleased/draft.md docs/typing-session.md]
    refute CIImpact.full_tests?(paths)
    tests = %w[test/check_hand_test.rb test/check_hand_shop_test.rb test/draft_helpers_shop_test.rb]
    files = tests + %w[test/definitions_test.rb test/shop_test.rb]
    assert_equal tests + ["test/definitions_test.rb"], CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
    %w[lib/sigfactory/project.rb bin/test test/test_helper.rb test/fixture/shop/Gemfile
       test/probes/a/new_cases.rb Gemfile.lock test/definitions_test.rb].each do |path|
      assert CIImpact.full_tests?(paths + [path]), path
    end
  end

  def test_library_edits_keep_the_ordinary_cli_and_shop_checks
    paths = %w[lib/sigfactory/interfaces.rb test/reflect_test.rb]
    refute CIImpact.full_tests?(paths)
    files = %w[test/cli_test.rb test/init_test.rb test/shop_test.rb test/reflect_test.rb]
    assert_equal files, CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
  end

  def test_shared_inputs_and_missing_evidence_keep_everything
    assert CIImpact.full?([])
    refute CIImpact.full?(CIImpact::TOOLING)
    assert CIImpact.full?(CIImpact::TOOLING + ["lib/sigfactory/assigned.rb"])
    assert CIImpact.full?(["lib/sigfactory/assigned.rb", "test/gone_test.rb"])
    %W[Gemfile.lock bin/probe test/test_helper.rb test/fixture/shop/Gemfile
       lib/sigfactory/contracts/gem/data.json lib/sigfactory/signatures.rb
       lib/sigfactory/signatures/writer.rb unknown].each do |file|
      assert CIImpact.full?([file, "test/definitions_test.rb"]), file
    end
    assert CIImpact.full?(["lib/sigfactory/assigned.rb"])
    refute CIImpact.full?(["lib/sigfactory/assigned.rb", "test/assigned_test.rb"])
  end

  def test_support_files_do_not_hide_a_change_to_the_program
    program = ["lib/sigfactory/assigned.rb"]
    with_test = program + ["test/assigned_test.rb"]
    support = %w[sig-deps/bundler.rbs .agents/skills/example/SKILL.md
                 test/probes/safe-calls/README.md verification/leaks/run.rb
                 verification/promises/Promises.lean verification/targets/keep_runs.rb]
    assert CIImpact.full?(program + support)
    refute CIImpact.full?(with_test + support)
    %w[test/test_helper.rb lib/sigfactory/reflect.rb verification/contracts/contracts_test.rb
       bin/probe test/probes/safe-calls/.probeignore].each do |input|
      assert CIImpact.full?(with_test + support + [input]), input
    end
  end

  def test_test_selection_keeps_the_historical_regressions_even_on_an_unrelated_edit
    paths = %w[lib/sigfactory/interfaces.rb test/reflect_test.rb]
    files = %w[test/definitions_test.rb test/contract_types_test.rb test/interfaces_shop_test.rb test/reflect_test.rb test/booted_contracts_test.rb]
    assert_equal files.take(4), CIImpact.tests(paths, files, JSON.parse(File.read("test/times.json")))
  end

  def test_cli_changes_keep_the_timer_diagnostic_check
    paths = %w[lib/sigfactory/cli.rb test/cli_test.rb]
    files = %w[test/rbs_progress_test.rb test/shop_test.rb test/check_hand_shop_test.rb]
    times = { "RbsProgressTest#test_a_closed_reader_cannot_interrupt_a_round" => 5 }
    assert_equal files.take(2), CIImpact.tests(paths, files, times)
  end

  def test_changed_topics_keep_all_cases_and_other_topics_keep_plain_examples_and_a_shop
    files = Dir["test/probes/**/*cases*.rb"].sort
    paths = %w[lib/sigfactory/workspace.rb test/probes/route-parameters/new_cases.rb]
    selected = CIImpact.probes(paths, files)
    assert_operator selected.size, :<, files.size
    assert_empty files.grep(%r{/(route-parameters|expect-owners|group-dispatch)/}) - selected
    plain, shops = files.partition { |file| !File.read(file).match?(/^SHOP\s*=/) }
    assert_empty plain - selected
    assert_equal shops.map { File.dirname(_1) }.uniq, (selected & shops).map { File.dirname(_1) }.uniq
  end
end
